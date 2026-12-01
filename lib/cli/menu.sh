#!/usr/bin/env bash

cli_main_menu() {
    local choice
    while true; do
        echo ""
        echo "=========================================="
        echo "           Bash DBMS - Main Menu"
        echo "=========================================="
        echo "1) Create Database"
        echo "2) List Databases"
        echo "3) Connect to Database"
        echo "4) Drop Database"
        echo "5) Exit"
        echo "------------------------------------------"
        read -rp "Enter choice [1-5]: " choice
        choice="$(trim "$choice")"

        case "$choice" in
            1)
                read -rp "Enter database name: " db_name
                db_name="$(trim "$db_name")"
                storage_create_db "$db_name"
                ;;
            2)
                echo "Databases:"
                storage_list_dbs
                ;;
            3)
                read -rp "Enter database name to connect: " db_name
                db_name="$(trim "$db_name")"
                if [[ -n "$db_name" && -d "${DATA_DIR}/${db_name}" ]]; then
                    cli_database_menu "$db_name"
                else
                    echo "Database '${db_name}' does not exist."
                fi
                ;;
            4)
                read -rp "Enter database name to drop: " db_name
                db_name="$(trim "$db_name")"
                storage_drop_db "$db_name"
                ;;
            5)
                echo "Goodbye!"
                break
                ;;
            *)
                echo "Invalid option. Please choose between 1 and 5."
                ;;
        esac
    done
}

cli_create_table_prompt() {
    local db_name="$1"
    local tbl_name
    read -rp "Enter table name: " tbl_name
    tbl_name="$(trim "$tbl_name")"

    if ! validate_identifier "$tbl_name"; then
        echo "Error: Invalid table name '${tbl_name}'." >&2
        return 1
    fi

    local col_count
    read -rp "Enter number of columns: " col_count
    col_count="$(trim "$col_count")"
    if [[ ! "$col_count" =~ ^[1-9][0-9]*$ ]]; then
        echo "Error: Number of columns must be a positive integer." >&2
        return 1
    fi

    local meta_lines=""
    local has_pk=0
    local i
    for ((i = 1; i <= col_count; i++)); do
        echo "--- Column ${i} of ${col_count} ---"
        local col_name
        read -rp "Column name: " col_name
        col_name="$(trim "$col_name")"
        if ! validate_identifier "$col_name"; then
            echo "Error: Invalid column name '${col_name}'." >&2
            return 1
        fi

        local col_type
        read -rp "Datatype (int/str): " col_type
        col_type="$(trim "$col_type")"
        if ! validate_datatype_name "$col_type"; then
            echo "Error: Unsupported datatype '${col_type}'. Use int or str." >&2
            return 1
        fi

        local is_pk=0 not_null=0 is_unique=0 default_val=""
        if [[ "$has_pk" -eq 0 ]]; then
            local pk_ans
            read -rp "Is Primary Key? (y/n): " pk_ans
            if [[ "${pk_ans,,}" == "y" ]]; then
                is_pk=1
                not_null=1
                is_unique=1
                has_pk=1
            fi
        fi

        if [[ "$is_pk" -eq 0 ]]; then
            local nn_ans uq_ans
            read -rp "NOT NULL? (y/n): " nn_ans
            [[ "${nn_ans,,}" == "y" ]] && not_null=1

            read -rp "UNIQUE? (y/n): " uq_ans
            [[ "${uq_ans,,}" == "y" ]] && is_unique=1

            read -rp "Default value (leave empty for none): " default_val
        fi

        local line="${col_name}:${col_type}:${is_pk}:${not_null}:${is_unique}:${default_val}"
        if [[ -z "$meta_lines" ]]; then
            meta_lines="$line"
        else
            meta_lines="${meta_lines}"$'\n'"${line}"
        fi
    done

    storage_create_table "$db_name" "$tbl_name" "$meta_lines"
}

cli_database_menu() {
    local db_name="$1"
    local choice
    while true; do
        echo ""
        echo "=========================================="
        echo "   Database: [${db_name}]"
        echo "=========================================="
        echo "1) Create Table"
        echo "2) List Tables"
        echo "3) Drop Table"
        echo "4) Insert into Table"
        echo "5) Select from Table"
        echo "6) Delete from Table"
        echo "7) Update Table"
        echo "8) Back to Main Menu"
        echo "------------------------------------------"
        read -rp "Enter choice [1-8]: " choice
        choice="$(trim "$choice")"

        case "$choice" in
            1)
                cli_create_table_prompt "$db_name"
                ;;
            2)
                echo "Tables in ${db_name}:"
                storage_list_tables "$db_name"
                ;;
            3)
                read -rp "Enter table name to drop: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                storage_drop_table "$db_name" "$tbl_name"
                ;;
            4)
                read -rp "Enter table name: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                read -rp "Enter record values separated by '${DELIMITER}': " record
                engine_insert "$db_name" "$tbl_name" "$record"
                ;;
            5)
                read -rp "Enter table name: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                engine_select_all "$db_name" "$tbl_name"
                ;;
            6)
                read -rp "Enter table name: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                read -rp "Delete (1) By Primary Key or (2) All rows? [1/2]: " del_mode
                del_mode="$(trim "$del_mode")"
                if [[ "$del_mode" == "1" ]]; then
                    read -rp "Enter Primary Key value to delete: " pk_val
                    engine_delete_by_pk "$db_name" "$tbl_name" "$pk_val"
                elif [[ "$del_mode" == "2" ]]; then
                    engine_delete_all "$db_name" "$tbl_name"
                else
                    echo "Invalid delete option."
                fi
                ;;
            7)
                read -rp "Enter table name: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                read -rp "Enter Primary Key value of row to update: " pk_val
                read -rp "Enter new record values separated by '${DELIMITER}': " new_record
                engine_update "$db_name" "$tbl_name" "$pk_val" "$new_record"
                ;;
            8)
                break
                ;;
            *)
                echo "Invalid option. Please choose between 1 and 8."
                ;;
        esac
    done
}

