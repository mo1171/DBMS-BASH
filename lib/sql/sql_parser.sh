#!/usr/bin/env bash
# ==============================================================================
# lib/sql/parser.sh - SQL Query Parser & Dispatcher (Bonus Front Door)
# ==============================================================================
# Translates typed SQL statements into calls to lib/storage/ and lib/engine/.
# ==============================================================================

SQL_CURRENT_DB=""

# Strip surrounding single or double quotes and outer whitespace
sql_unquote() {
    local s
    s="$(trim "$1")"
    if [[ ( "$s" == \"*\" && "$s" == *\" ) || ( "$s" == \'*\' && "$s" == *\' ) ]]; then
        s="${s:1:${#s}-2}"
    fi
    echo "$s"
}

sql_print_help() {
    cat <<EOF
Supported SQL Commands:
  CREATE DATABASE <db_name>;
  SHOW DATABASES;
  USE <db_name>;
  DROP DATABASE <db_name>;
  SHOW TABLES;
  CREATE TABLE <tbl> (<col> <int|str> [PK] [NOT NULL] [UNIQUE] [DEFAULT <val>], ...);
  DROP TABLE <tbl>;
  INSERT INTO <tbl> VALUES (<v1>, <v2>, ...);
  SELECT * FROM <tbl> [WHERE <col> = <val>];
  UPDATE <tbl> SET <col1>=<v1>, ... WHERE <pk_col>=<pk_val>;
  DELETE FROM <tbl> [WHERE <pk_col> = <pk_val>];
  HELP; | EXIT; | QUIT;
EOF
}

sql_console() {
    echo "=========================================="
    echo "       Bash DBMS - SQL Console "
    echo "=========================================="
    echo "End queries with ';' or type 'exit;' to quit. Type 'help;' for syntax."
    echo ""

    local buffer=""
    local line
    while true; do
        local prompt="dbms"
        [[ -n "$SQL_CURRENT_DB" ]] && prompt="dbms(${SQL_CURRENT_DB})"
        if ! read -rp "${prompt}> " line; then
            echo ""
            break
        fi

        line="$(trim "$line")"
        [[ -z "$line" ]] && continue

        if [[ "${line,,}" == "exit" || "${line,,}" == "quit" || "${line,,}" == "exit;" || "${line,,}" == "quit;" ]]; then
            echo "Goodbye!"
            break
        fi

        buffer="${buffer} ${line}"
        buffer="$(trim "$buffer")"

        if [[ "$buffer" == *";" ]]; then
            local clean_query="${buffer%;}"
            clean_query="$(trim "$clean_query")"
            sql_execute "$clean_query"
            buffer=""
        fi
    done
}

# Parse CREATE TABLE <tbl> (<col_defs>)
sql_handle_create_table() {
    local query="$1"
    if [[ -z "$SQL_CURRENT_DB" ]]; then
        echo "Error: No database selected. Run 'USE <db_name>;' first." >&2
        return 1
    fi

    if [[ ! "$query" =~ ^[Cc][Rr][Ee][Aa][Tt][Ee][[:space:]]+[Tt][Aa][Bb][Ll][Ee][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]*\((.*)\)$ ]]; then
        echo "Error: Invalid CREATE TABLE syntax." >&2
        return 1
    fi

    local tbl_name="${BASH_REMATCH[1]}"
    local cols_raw="${BASH_REMATCH[2]}"
    local meta_lines=""

    local -a col_defs=()
    IFS=',' read -ra col_defs <<< "$cols_raw"

    local def
    for def in "${col_defs[@]}"; do
        def="$(trim "$def")"
        [[ -z "$def" ]] && continue

        local -a tokens=()
        read -ra tokens <<< "$def"
        local col_name="${tokens[0]}"
        local col_type="${tokens[1]}"

        if ! validate_identifier "$col_name"; then
            echo "Error: Invalid column name '${col_name}'." >&2
            return 1
        fi
        if ! validate_datatype_name "$col_type"; then
            echo "Error: Unsupported datatype '${col_type}'." >&2
            return 1
        fi

        local is_pk=0 not_null=0 is_unique=0 default_val=""
        local i=2
        while [[ "$i" -lt "${#tokens[@]}" ]]; do
            local tok="${tokens[$i]^^}"
            case "$tok" in
                PK|PRIMARY)
                    is_pk=1
                    not_null=1
                    is_unique=1
                    if [[ "$tok" == "PRIMARY" && "${tokens[$((i+1))]^^}" == "KEY" ]]; then
                        ((i++))
                    fi
                    ;;
                NOT)
                    if [[ "${tokens[$((i+1))]^^}" == "NULL" ]]; then
                        not_null=1
                        ((i++))
                    fi
                    ;;
                UNIQUE)
                    is_unique=1
                    ;;
                DEFAULT)
                    default_val="$(sql_unquote "${tokens[$((i+1))]}")"
                    ((i++))
                    ;;
            esac
            ((i++))
        done

        local meta_line="${col_name}:${col_type}:${is_pk}:${not_null}:${is_unique}:${default_val}"
        if [[ -z "$meta_lines" ]]; then
            meta_lines="$meta_line"
        else
            meta_lines="${meta_lines}"$'\n'"${meta_line}"
        fi
    done

    storage_create_table "$SQL_CURRENT_DB" "$tbl_name" "$meta_lines"
}

# Parse INSERT INTO <tbl> VALUES (<v1>, <v2>, ...)
sql_handle_insert() {
    local query="$1"
    if [[ -z "$SQL_CURRENT_DB" ]]; then
        echo "Error: No database selected. Run 'USE <db_name>;' first." >&2
        return 1
    fi

    if [[ ! "$query" =~ ^[Ii][Nn][Ss][Ee][Rr][Tt][[:space:]]+[Ii][Nn][Tt][Oo][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]+[Vv][Aa][Ll][Uu][Ee][Ss][[:space:]]*\((.*)\)$ ]]; then
        echo "Error: Invalid INSERT syntax. Use: INSERT INTO <table> VALUES (v1, v2, ...)" >&2
        return 1
    fi

    local tbl_name="${BASH_REMATCH[1]}"
    local vals_raw="${BASH_REMATCH[2]}"
    local delim="${DELIMITER:-:}"

    local -a raw_vals=()
    IFS=',' read -ra raw_vals <<< "${vals_raw},_end_"
    unset 'raw_vals[-1]'

    local -a clean_vals=()
    local v
    for v in "${raw_vals[@]}"; do
        clean_vals+=("$(sql_unquote "$v")")
    done

    local row_data
    row_data=$(IFS="$delim"; echo "${clean_vals[*]}")
    engine_insert "$SQL_CURRENT_DB" "$tbl_name" "$row_data" && echo "1 row inserted."
}

# Parse SELECT * FROM <tbl> [WHERE <col> = <val>]
sql_handle_select() {
    local query="$1"
    if [[ -z "$SQL_CURRENT_DB" ]]; then
        echo "Error: No database selected. Run 'USE <db_name>;' first." >&2
        return 1
    fi

    if [[ "$query" =~ ^[Ss][Ee][Ll][Ee][Cc][Tt][[:space:]]+\*[[:space:]]+[Ff][Rr][Oo][Mm][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]+[Ww][Hh][Ee][Rr][Ee][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]*=[[:space:]]*(.+)$ ]]; then
        local tbl_name="${BASH_REMATCH[1]}"
        local filter_col="${BASH_REMATCH[2]}"
        local filter_val
        filter_val="$(sql_unquote "${BASH_REMATCH[3]}")"

        local meta_file="${DATA_DIR}/${SQL_CURRENT_DB}/${tbl_name}.meta"
        local data_file="${DATA_DIR}/${SQL_CURRENT_DB}/${tbl_name}.data"
        if [[ ! -f "$meta_file" || ! -f "$data_file" ]]; then
            echo "Error: Table '${tbl_name}' does not exist." >&2
            return 1
        fi

        local col_idx=-1 idx=0 col_name _rest
        while IFS=: read -r col_name _rest || [[ -n "$col_name" ]]; do
            if [[ "$col_name" == "$filter_col" ]]; then
                col_idx="$idx"
                break
            fi
            ((idx++))
        done < "$meta_file"

        if [[ "$col_idx" -eq -1 ]]; then
            echo "Error: Column '${filter_col}' not found in '${tbl_name}'." >&2
            return 1
        fi

        local delim="${DELIMITER:-:}"
        local line
        while IFS= read -r line || [[ -n "$line" ]]; do
            local -a fields=()
            IFS="$delim" read -ra fields <<< "${line}${delim}_end_"
            if [[ "${fields[$col_idx]}" == "$filter_val" ]]; then
                echo "$line"
            fi
        done < "$data_file"
    elif [[ "$query" =~ ^[Ss][Ee][Ll][Ee][Cc][Tt][[:space:]]+\*[[:space:]]+[Ff][Rr][Oo][Mm][[:space:]]+([a-zA-Z0-9_]+)$ ]]; then
        local tbl_name="${BASH_REMATCH[1]}"
        engine_select_all "$SQL_CURRENT_DB" "$tbl_name"
    else
        echo "Error: Invalid SELECT syntax. Use: SELECT * FROM <table> [WHERE col = val]" >&2
        return 1
    fi
}

# Parse UPDATE <tbl> SET col1=v1, col2=v2 WHERE <pk_col>=<pk_val>
sql_handle_update() {
    local query="$1"
    if [[ -z "$SQL_CURRENT_DB" ]]; then
        echo "Error: No database selected. Run 'USE <db_name>;' first." >&2
        return 1
    fi

    if [[ ! "$query" =~ ^[Uu][Pp][Dd][Aa][Tt][Ee][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]+[Ss][Ee][Tt][[:space:]]+(.+)[[:space:]]+[Ww][Hh][Ee][Rr][Ee][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]*=[[:space:]]*(.+)$ ]]; then
        echo "Error: Invalid UPDATE syntax. Use: UPDATE <table> SET col=val WHERE pk_col=pk_val" >&2
        return 1
    fi

    local tbl_name="${BASH_REMATCH[1]}"
    local set_clause="${BASH_REMATCH[2]}"
    local pk_col="${BASH_REMATCH[3]}"
    local pk_val
    pk_val="$(sql_unquote "${BASH_REMATCH[4]}")"

    local meta_file="${DATA_DIR}/${SQL_CURRENT_DB}/${tbl_name}.meta"
    local data_file="${DATA_DIR}/${SQL_CURRENT_DB}/${tbl_name}.data"
    local delim="${DELIMITER:-:}"

    if [[ ! -f "$meta_file" || ! -f "$data_file" ]]; then
        echo "Error: Table '${tbl_name}' does not exist." >&2
        return 1
    fi

    # Load column names and find PK index
    local -a col_names=()
    local pk_index=-1 idx=0 col_name datatype is_pk _rest
    while IFS=: read -r col_name datatype is_pk _rest || [[ -n "$col_name" ]]; do
        col_names+=("$col_name")
        if [[ "$is_pk" == "1" ]]; then
            pk_index="$idx"
        fi
        ((idx++))
    done < "$meta_file"

    if [[ "$pk_index" -eq -1 || "${col_names[$pk_index]}" != "$pk_col" ]]; then
        echo "Error: WHERE clause must match table Primary Key column." >&2
        return 1
    fi

    # Read current row values
    local -a current_fields=()
    local found=0 line
    while IFS= read -r line || [[ -n "$line" ]]; do
        IFS="$delim" read -ra current_fields <<< "${line}${delim}_end_"
        unset 'current_fields[-1]'
        if [[ "${current_fields[$pk_index]}" == "$pk_val" ]]; then
            found=1
            break
        fi
    done < "$data_file"

    if [[ "$found" -eq 0 ]]; then
        echo "Error: No row found with ${pk_col}='${pk_val}'." >&2
        return 1
    fi

    # Apply SET assignments to current_fields
    local -a assignments=()
    IFS=',' read -ra assignments <<< "$set_clause"
    local assign
    for assign in "${assignments[@]}"; do
        if [[ "$assign" =~ ^[[:space:]]*([a-zA-Z0-9_]+)[[:space:]]*=[[:space:]]*(.+)$ ]]; then
            local target_col="${BASH_REMATCH[1]}"
            local new_val
            new_val="$(sql_unquote "${BASH_REMATCH[2]}")"
            local matched=0 j
            for ((j = 0; j < ${#col_names[@]}; j++)); do
                if [[ "${col_names[$j]}" == "$target_col" ]]; then
                    current_fields[$j]="$new_val"
                    matched=1
                    break
                fi
            done
            if [[ "$matched" -eq 0 ]]; then
                echo "Error: Unknown column '${target_col}'." >&2
                return 1
            fi
        else
            echo "Error: Invalid SET assignment '${assign}'." >&2
            return 1
        fi
    done

    local new_row_data
    new_row_data=$(IFS="$delim"; echo "${current_fields[*]}")
    engine_update "$SQL_CURRENT_DB" "$tbl_name" "$pk_val" "$new_row_data" && echo "1 row updated."
}

# Parse DELETE FROM <tbl> [WHERE <pk_col> = <pk_val>]
sql_handle_delete() {
    local query="$1"
    if [[ -z "$SQL_CURRENT_DB" ]]; then
        echo "Error: No database selected. Run 'USE <db_name>;' first." >&2
        return 1
    fi

    if [[ "$query" =~ ^[Dd][Ee][Ll][Ee][Tt][Ee][[:space:]]+[Ff][Rr][Oo][Mm][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]+[Ww][Hh][Ee][Rr][Ee][[:space:]]+([a-zA-Z0-9_]+)[[:space:]]*=[[:space:]]*(.+)$ ]]; then
        local tbl_name="${BASH_REMATCH[1]}"
        local pk_val
        pk_val="$(sql_unquote "${BASH_REMATCH[3]}")"
        engine_delete_by_pk "$SQL_CURRENT_DB" "$tbl_name" "$pk_val" && echo "1 row deleted."
    elif [[ "$query" =~ ^[Dd][Ee][Ll][Ee][Tt][Ee][[:space:]]+[Ff][Rr][Oo][Mm][[:space:]]+([a-zA-Z0-9_]+)$ ]]; then
        local tbl_name="${BASH_REMATCH[1]}"
        engine_delete_all "$SQL_CURRENT_DB" "$tbl_name" && echo "All rows deleted from '${tbl_name}'."
    else
        echo "Error: Invalid DELETE syntax." >&2
        return 1
    fi
}

# Execute a single SQL statement (without trailing semicolon)
sql_execute() {
    local sql
    sql="$(trim "$1")"
    [[ -z "$sql" ]] && return 0

    local upper_sql="${sql^^}"

    if [[ "$upper_sql" == "HELP" ]]; then
        sql_print_help
    elif [[ "$upper_sql" == "SHOW DATABASES" ]]; then
        storage_list_dbs
    elif [[ "$upper_sql" == "SHOW TABLES" ]]; then
        if [[ -z "$SQL_CURRENT_DB" ]]; then
            echo "Error: No database selected." >&2
            return 1
        fi
        storage_list_tables "$SQL_CURRENT_DB"
    elif [[ "$sql" =~ ^[Uu][Ss][Ee][[:space:]]+([a-zA-Z0-9_]+)$ ]]; then
        local db="${BASH_REMATCH[1]}"
        if [[ -d "${DATA_DIR}/${db}" ]]; then
            SQL_CURRENT_DB="$db"
            echo "Database changed to '${SQL_CURRENT_DB}'."
        else
            echo "Error: Database '${db}' does not exist." >&2
            return 1
        fi
    elif [[ "$sql" =~ ^[Cc][Rr][Ee][Aa][Tt][Ee][[:space:]]+[Dd][Aa][Tt][Aa][Bb][Aa][Ss][Ee][[:space:]]+(.+)$ ]]; then
        storage_create_db "$(trim "${BASH_REMATCH[1]}")"
    elif [[ "$sql" =~ ^[Dd][Rr][Oo][Pp][[:space:]]+[Dd][Aa][Tt][Aa][Bb][Aa][Ss][Ee][[:space:]]+(.+)$ ]]; then
        local db
        db="$(trim "${BASH_REMATCH[1]}")"
        storage_drop_db "$db"
        [[ "$SQL_CURRENT_DB" == "$db" ]] && SQL_CURRENT_DB=""
    elif [[ "$upper_sql" == CREATE\ TABLE* ]]; then
        sql_handle_create_table "$sql"
    elif [[ "$sql" =~ ^[Dd][Rr][Oo][Pp][[:space:]]+[Tt][Aa][Bb][Ll][Ee][[:space:]]+(.+)$ ]]; then
        if [[ -z "$SQL_CURRENT_DB" ]]; then
            echo "Error: No database selected." >&2
            return 1
        fi
        storage_drop_table "$SQL_CURRENT_DB" "$(trim "${BASH_REMATCH[1]}")"
    elif [[ "$upper_sql" == INSERT\ INTO* ]]; then
        sql_handle_insert "$sql"
    elif [[ "$upper_sql" == SELECT* ]]; then
        sql_handle_select "$sql"
    elif [[ "$upper_sql" == UPDATE* ]]; then
        sql_handle_update "$sql"
    elif [[ "$upper_sql" == DELETE\ FROM* ]]; then
        sql_handle_delete "$sql"
    else
        echo "Error: Unsupported SQL statement: ${sql}" >&2
        return 1
    fi
}
