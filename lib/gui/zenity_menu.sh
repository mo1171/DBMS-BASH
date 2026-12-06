#!/usr/bin/env bash
# ==============================================================================
# lib/gui/zenity_menu.sh - Zenity Graphical Interface (Bonus Front Door)
# ==============================================================================
# Graphical alternative to CLI text menus. Delegates all logic to lib/storage/
# and lib/engine/.
# ==============================================================================

gui_main_menu() {
    if ! command -v zenity &>/dev/null; then
        echo "Error: Zenity is not installed. Please install zenity or use CLI/SQL mode." >&2
        return 1
    fi

    while true; do
        local choice
        choice=$(zenity --list --title="Bash DBMS - Main Menu" \
            --text="Choose an operation:" \
            --column="Option" --column="Action" \
            "1" "Create Database" \
            "2" "List Databases" \
            "3" "Connect to Database" \
            "4" "Drop Database" \
            "5" "Exit" \
            --height=320 --width=420 2>/dev/null)

        case "$choice" in
            1)
                local db_name
                db_name=$(zenity --entry --title="Create Database" --text="Enter Database Name:" 2>/dev/null) || continue
                db_name="$(trim "$db_name")"
                local out
                if out=$(storage_create_db "$db_name" 2>&1); then
                    zenity --info --title="Success" --text="$out" 2>/dev/null
                else
                    zenity --error --title="Error" --text="$out" 2>/dev/null
                fi
                ;;
            2)
                local dbs
                dbs=$(storage_list_dbs)
                zenity --info --title="Databases" --text="Existing Databases:\n\n${dbs:-(None)}" 2>/dev/null
                ;;
            3)
                local db_name
                db_name=$(zenity --entry --title="Connect to Database" --text="Enter Database Name:" 2>/dev/null) || continue
                db_name="$(trim "$db_name")"
                if validate_identifier "$db_name" && [[ -d "${DATA_DIR}/${db_name}" ]]; then
                    gui_database_menu "$db_name"
                else
                    zenity --error --title="Error" --text="Database '${db_name}' does not exist." 2>/dev/null
                fi
                ;;
            4)
                local db_name
                db_name=$(zenity --entry --title="Drop Database" --text="Enter Database Name to Drop:" 2>/dev/null) || continue
                db_name="$(trim "$db_name")"
                local out
                if out=$(storage_drop_db "$db_name" 2>&1); then
                    zenity --info --title="Success" --text="$out" 2>/dev/null
                else
                    zenity --error --title="Error" --text="$out" 2>/dev/null
                fi
                ;;
            5|"")
                break
                ;;
        esac
    done
}

gui_create_table_prompt() {
    local db_name="$1"
    local tbl_name
    tbl_name=$(zenity --entry --title="Create Table" --text="Enter Table Name:" 2>/dev/null) || return 1
    tbl_name="$(trim "$tbl_name")"

    if ! validate_identifier "$tbl_name"; then
        zenity --error --title="Error" --text="Invalid table name '${tbl_name}'." 2>/dev/null
        return 1
    fi

    local col_count
    col_count=$(zenity --entry --title="Create Table" --text="Enter number of columns:" 2>/dev/null) || return 1
    col_count="$(trim "$col_count")"
    if [[ ! "$col_count" =~ ^[1-9][0-9]*$ ]]; then
        zenity --error --title="Error" --text="Number of columns must be a positive integer." 2>/dev/null
        return 1
    fi

    local meta_lines="" has_pk=0 i
    local -A seen_cols=()
    for ((i = 1; i <= col_count; i++)); do
        local col_name
        col_name=$(zenity --entry --title="Column ${i}/${col_count}" --text="Column name:" 2>/dev/null) || return 1
        col_name="$(trim "$col_name")"
        if ! validate_identifier "$col_name"; then
            zenity --error --title="Error" --text="Invalid column name '${col_name}'." 2>/dev/null
            return 1
        fi
        if [[ -n "${seen_cols[$col_name]}" ]]; then
            zenity --error --title="Error" --text="Duplicate column name '${col_name}'." 2>/dev/null
            return 1
        fi
        seen_cols["$col_name"]=1

        local col_type
        col_type=$(zenity --list --radiolist --title="Column ${i}: Datatype" \
            --column="Select" --column="Type" \
            TRUE "int" FALSE "str" --height=200 --width=280 2>/dev/null) || return 1

        local is_pk=0 not_null=0 is_unique=0 default_val=""
        if [[ "$has_pk" -eq 0 ]]; then
            if zenity --question --title="Primary Key" --text="Make '${col_name}' the Primary Key?" 2>/dev/null; then
                is_pk=1
                not_null=1
                is_unique=1
                has_pk=1
            fi
        fi

        if [[ "$is_pk" -eq 0 ]]; then
            zenity --question --title="Constraint" --text="Set '${col_name}' as NOT NULL?" 2>/dev/null && not_null=1
            zenity --question --title="Constraint" --text="Set '${col_name}' as UNIQUE?" 2>/dev/null && is_unique=1
            default_val=$(zenity --entry --title="Default Value" --text="Default value for '${col_name}' (leave blank for none):" 2>/dev/null || true)
            if [[ -n "$default_val" ]] && ! validate_datatype "$default_val" "$col_type"; then
                zenity --error --title="Error" --text="Invalid default value '${default_val}' for ${col_type} column '${col_name}'." 2>/dev/null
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

    local out
    if out=$(storage_create_table "$db_name" "$tbl_name" "$meta_lines" 2>&1); then
        zenity --info --title="Success" --text="$out" 2>/dev/null
    else
        zenity --error --title="Error" --text="$out" 2>/dev/null
    fi
}

gui_insert_prompt() {
    local db_name="$1"
    local tbl_name="$2"
    local delim="${DELIMITER:-:}"
    local meta_file="${DATA_DIR}/${db_name}/${tbl_name}.meta"

    if [[ ! -f "$meta_file" ]]; then
        zenity --error --title="Error" --text="Table '${tbl_name}' does not exist." 2>/dev/null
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
    local -a row_vals=()
    local i
    for ((i = 0; i < total; i++)); do
        local tags="${col_types[$i]}"
        [[ "${col_pks[$i]}" == "1" ]] && tags+=", PK"
        [[ "${col_pks[$i]}" != "1" && "${col_nns[$i]}" == "1" ]] && tags+=", NOT NULL"
        [[ "${col_pks[$i]}" != "1" && "${col_uqs[$i]}" == "1" ]] && tags+=", UNIQUE"
        [[ -n "${col_defs[$i]}" ]] && tags+=", DEFAULT=${col_defs[$i]}"

        local val
        val=$(zenity --entry --title="Insert into ${tbl_name} ($((i + 1))/${total})" \
            --text="Column: ${col_names[$i]} (${tags})" 2>/dev/null) || return 1
        val="$(normalize_null "$val")"
        row_vals+=("$val")
    done

    local record out
    record=$(IFS="$delim"; printf '%s' "${row_vals[*]}")
    if out=$(engine_insert "$db_name" "$tbl_name" "$record" 2>&1); then
        zenity --info --title="Success" --text="Row inserted successfully." 2>/dev/null
    else
        zenity --error --title="Validation Error" --text="$out" 2>/dev/null
    fi
}

gui_database_menu() {
    local db_name="$1"
    while true; do
        local choice
        choice=$(zenity --list --title="Bash DBMS - Database: ${db_name}" \
            --text="Choose a table operation:" \
            --column="Option" --column="Action" \
            "1" "Create Table" \
            "2" "List Tables" \
            "3" "Drop Table" \
            "4" "Insert into Table" \
            "5" "Select from Table" \
            "6" "Delete from Table" \
            "7" "Update Table" \
            "8" "Back to Main Menu" \
            --height=380 --width=440 2>/dev/null)

        case "$choice" in
            1)
                gui_create_table_prompt "$db_name"
                ;;
            2)
                local tables
                tables=$(storage_list_tables "$db_name")
                zenity --info --title="Tables in ${db_name}" --text="${tables:-(No tables found)}" 2>/dev/null
                ;;
            3)
                local tbl_name out
                tbl_name=$(zenity --entry --title="Drop Table" --text="Enter Table Name to Drop:" 2>/dev/null) || continue
                tbl_name="$(trim "$tbl_name")"
                if out=$(storage_drop_table "$db_name" "$tbl_name" 2>&1); then
                    zenity --info --title="Success" --text="$out" 2>/dev/null
                else
                    zenity --error --title="Error" --text="$out" 2>/dev/null
                fi
                ;;
            4)
                local tbl_name
                tbl_name=$(zenity --entry --title="Insert" --text="Enter Table Name:" 2>/dev/null) || continue
                tbl_name="$(trim "$tbl_name")"
                gui_insert_prompt "$db_name" "$tbl_name"
                ;;
            5)
                local tbl_name out
                tbl_name=$(zenity --entry --title="Select" --text="Enter Table Name:" 2>/dev/null) || continue
                tbl_name="$(trim "$tbl_name")"
                if out=$(engine_select_all "$db_name" "$tbl_name" 2>&1); then
                    echo "$out" | zenity --text-info --title="Records in ${tbl_name}" --font="monospace 10" --width=560 --height=360 2>/dev/null
                else
                    zenity --error --title="Error" --text="$out" 2>/dev/null
                fi
                ;;
            6)
                local tbl_name del_mode out
                tbl_name=$(zenity --entry --title="Delete" --text="Enter Table Name:" 2>/dev/null) || continue
                tbl_name="$(trim "$tbl_name")"
                del_mode=$(zenity --list --title="Delete Mode" --column="Mode" --column="Description" \
                    "1" "Delete row by Primary Key" "2" "Delete ALL rows" --height=200 --width=360 2>/dev/null) || continue
                if [[ "$del_mode" == "1" ]]; then
                    local pk_val
                    pk_val=$(zenity --entry --title="Delete by PK" --text="Enter Primary Key value:" 2>/dev/null) || continue
                    if out=$(engine_delete_by_pk "$db_name" "$tbl_name" "$pk_val" 2>&1); then
                        zenity --info --title="Success" --text="Row deleted." 2>/dev/null
                    else
                        zenity --error --title="Error" --text="$out" 2>/dev/null
                    fi
                elif [[ "$del_mode" == "2" ]]; then
                    if out=$(engine_delete_all "$db_name" "$tbl_name" 2>&1); then
                        zenity --info --title="Success" --text="All rows deleted." 2>/dev/null
                    else
                        zenity --error --title="Error" --text="$out" 2>/dev/null
                    fi
                fi
                ;;
            7)
                local tbl_name pk_val new_record out
                tbl_name=$(zenity --entry --title="Update" --text="Enter Table Name:" 2>/dev/null) || continue
                tbl_name="$(trim "$tbl_name")"
                pk_val=$(zenity --entry --title="Update ${tbl_name}" --text="Enter Primary Key of row to update:" 2>/dev/null) || continue
                new_record=$(zenity --entry --title="Update ${tbl_name}" --text="Enter new values separated by '${DELIMITER}':" 2>/dev/null) || continue
                new_record="$(normalize_delimited_nulls "$new_record")"
                if out=$(engine_update "$db_name" "$tbl_name" "$pk_val" "$new_record" 2>&1); then
                    zenity --info --title="Success" --text="Row updated successfully." 2>/dev/null
                else
                    zenity --error --title="Validation Error" --text="$out" 2>/dev/null
                fi
                ;;
            8|"")
                break
                ;;
        esac
    done
}
