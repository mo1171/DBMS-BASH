#!/usr/bin/env bash

cli_pause() {
    echo ""
    read -rp "Press Enter to continue..." _ || true
}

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
        if ! read -rp "Enter choice [1-5]: " choice; then
            echo ""
            break
        fi
        choice="$(trim "$choice")"

        case "$choice" in
            1)
                read -rp "Enter database name: " db_name || break
                db_name="$(trim "$db_name")"
                echo "------------------------------------------"
                storage_create_db "$db_name"
                cli_pause
                ;;
            2)
                echo "------------------------------------------"
                echo "Databases:"
                local dbs
                dbs="$(storage_list_dbs)"
                if [[ -z "$dbs" ]]; then
                    echo "  (No databases found)"
                else
                    echo "$dbs"
                fi
                cli_pause
                ;;
            3)
                read -rp "Enter database name to connect: " db_name || break
                db_name="$(trim "$db_name")"
                if validate_identifier "$db_name" && [[ -d "${DATA_DIR}/${db_name}" ]]; then
                    cli_database_menu "$db_name"
                else
                    echo "------------------------------------------"
                    echo "Error: Database '${db_name}' does not exist."
                    cli_pause
                fi
                ;;
            4)
                read -rp "Enter database name to drop: " db_name || break
                db_name="$(trim "$db_name")"
                echo "------------------------------------------"
                storage_drop_db "$db_name"
                cli_pause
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
    read -rp "Enter table name: " tbl_name || return 1
    tbl_name="$(trim "$tbl_name")"

    if ! validate_identifier "$tbl_name"; then
        echo "Error: Invalid table name '${tbl_name}'." >&2
        return 1
    fi

    local col_count
    read -rp "Enter number of columns: " col_count || return 1
    col_count="$(trim "$col_count")"
    if [[ ! "$col_count" =~ ^[1-9][0-9]*$ ]]; then
        echo "Error: Number of columns must be a positive integer." >&2
        return 1
    fi

    local meta_lines=""
    local has_pk=0
    local -a seen_cols=()
    local i
    for ((i = 1; i <= col_count; i++)); do
        echo "--- Column ${i} of ${col_count} ---"
        local col_name
        read -rp "Column name: " col_name || return 1
        col_name="$(trim "$col_name")"
        if ! validate_identifier "$col_name"; then
            echo "Error: Invalid column name '${col_name}'." >&2
            return 1
        fi
        local existing
        for existing in "${seen_cols[@]}"; do
            if [[ "$existing" == "$col_name" ]]; then
                echo "Error: Duplicate column name '${col_name}'." >&2
                return 1
            fi
        done
        seen_cols+=("$col_name")

        local col_type
        read -rp "Datatype (int/str): " col_type || return 1
        col_type="$(trim "$col_type")"
        if ! validate_datatype_name "$col_type"; then
            echo "Error: Unsupported datatype '${col_type}'. Use int or str." >&2
            return 1
        fi

        local is_pk=0 not_null=0 is_unique=0 default_val=""
        if [[ "$has_pk" -eq 0 ]]; then
            local pk_ans
            read -rp "Is Primary Key? (y/n): " pk_ans || return 1
            if [[ "${pk_ans,,}" == "y" ]]; then
                is_pk=1
                not_null=1
                is_unique=1
                has_pk=1
            fi
        fi

        if [[ "$is_pk" -eq 0 ]]; then
            local nn_ans uq_ans
            read -rp "NOT NULL? (y/n): " nn_ans || return 1
            [[ "${nn_ans,,}" == "y" ]] && not_null=1

            read -rp "UNIQUE? (y/n): " uq_ans || return 1
            [[ "${uq_ans,,}" == "y" ]] && is_unique=1

            read -rp "Default value (leave empty for none): " default_val || return 1
            if [[ -n "$default_val" ]] && ! validate_datatype "$default_val" "$col_type"; then
                echo "Error: Invalid default ${col_type} value '${default_val}'." >&2
                return 1
            fi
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

cli_insert_prompt() {
    local db_name="$1"
    local tbl_name="$2"
    local delim="${DELIMITER:-:}"
    local meta_file="${DATA_DIR}/${db_name}/${tbl_name}.meta"

    if [[ ! -f "$meta_file" ]]; then
        echo "Error: Table '${tbl_name}' does not exist." >&2
        return 1
    fi

    local -a col_names=() col_types=() col_pks=() col_nns=() col_uqs=() col_defs=()
    local col_name datatype is_pk not_null is_unique default_val
    while IFS=: read -r col_name datatype is_pk not_null is_unique default_val || [[ -n "$col_name" ]]; do
        col_names+=("$col_name")
        col_types+=("$datatype")
        col_pks+=("$is_pk")
        col_nns+=("$not_null")
        col_uqs+=("$is_unique")
        col_defs+=("$default_val")
    done < "$meta_file"

    local total="${#col_names[@]}"
    echo "------------------------------------------"
    echo "Table '${tbl_name}' requires ${total} value(s):"

    local -a row_vals=()
    local i
    for ((i = 0; i < total; i++)); do
        local tags="${col_types[$i]}"
        [[ "${col_pks[$i]}" == "1" ]] && tags+=", PK"
        [[ "${col_pks[$i]}" != "1" && "${col_nns[$i]}" == "1" ]] && tags+=", NOT NULL"
        [[ "${col_pks[$i]}" != "1" && "${col_uqs[$i]}" == "1" ]] && tags+=", UNIQUE"
        [[ -n "${col_defs[$i]}" ]] && tags+=", DEFAULT=${col_defs[$i]}"

        local val
        read -rp "  [$((i + 1))/${total}] ${col_names[$i]} (${tags}): " val || return 1
        val="$(normalize_null "$val")"
        row_vals+=("$val")
    done

    local record
    record=$(IFS="$delim"; printf '%s' "${row_vals[*]}")
    if engine_insert "$db_name" "$tbl_name" "$record"; then
        echo "Row inserted successfully."
    fi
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
        if ! read -rp "Enter choice [1-8]: " choice; then
            echo ""
            break
        fi
        choice="$(trim "$choice")"

        case "$choice" in
            1)
                echo "------------------------------------------"
                cli_create_table_prompt "$db_name"
                cli_pause
                ;;
            2)
                echo "------------------------------------------"
                echo "Tables in ${db_name}:"
                local tbls
                tbls="$(storage_list_tables "$db_name")"
                if [[ -z "$tbls" ]]; then
                    echo "  (No tables found)"
                else
                    echo "$tbls"
                fi
                cli_pause
                ;;
            3)
                read -rp "Enter table name to drop: " tbl_name || break
                tbl_name="$(trim "$tbl_name")"
                echo "------------------------------------------"
                storage_drop_table "$db_name" "$tbl_name"
                cli_pause
                ;;
            4)
                read -rp "Enter table name: " tbl_name || break
                tbl_name="$(trim "$tbl_name")"
                cli_insert_prompt "$db_name" "$tbl_name"
                cli_pause
                ;;
            5)
                read -rp "Enter table name: " tbl_name || break
                tbl_name="$(trim "$tbl_name")"
                echo "------------------------------------------"
                engine_select_all "$db_name" "$tbl_name"
                cli_pause
                ;;
            6)
                read -rp "Enter table name: " tbl_name || break
                tbl_name="$(trim "$tbl_name")"
                read -rp "Delete (1) By Primary Key or (2) All rows? [1/2]: " del_mode || break
                del_mode="$(trim "$del_mode")"
                echo "------------------------------------------"
                if [[ "$del_mode" == "1" ]]; then
                    read -rp "Enter Primary Key value to delete: " pk_val || break
                    if engine_delete_by_pk "$db_name" "$tbl_name" "$pk_val"; then
                        echo "Row deleted successfully."
                    fi
                elif [[ "$del_mode" == "2" ]]; then
                    if engine_delete_all "$db_name" "$tbl_name"; then
                        echo "All rows deleted from '${tbl_name}'."
                    fi
                else
                    echo "Invalid delete option."
                fi
                cli_pause
                ;;
            7)
                read -rp "Enter table name: " tbl_name || break
                tbl_name="$(trim "$tbl_name")"
                read -rp "Enter Primary Key value of row to update: " pk_val || break
                read -rp "Enter new record values separated by '${DELIMITER}': " new_record || break
                new_record="$(normalize_delimited_nulls "$new_record")"
                echo "------------------------------------------"
                if engine_update "$db_name" "$tbl_name" "$pk_val" "$new_record"; then
                    echo "Row updated successfully."
                fi
                cli_pause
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

