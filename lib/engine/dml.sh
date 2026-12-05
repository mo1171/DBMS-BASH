#!/usr/bin/env bash
# ==============================================================================
# lib/engine/dml.sh - Core Query and Row Operations (DML)
# ==============================================================================

# Validate a delimited row against .meta rules (DEFAULT, NOT NULL, TYPE, UNIQUE, PK)
# Outputs the validated row (with defaults applied) to stdout on success
# Usage: engine_validate_row <meta_file> <data_file> <row_data> [exclude_row]
engine_validate_row() {
    local meta_file="$1"
    local data_file="$2"
    local row_data="$3"
    local exclude_row="${4:-0}"
    local delim="${DELIMITER:-:}"

    local -a values=()
    IFS="$delim" read -ra values <<< "${row_data}${delim}_end_"
    unset 'values[-1]'

    local col_count
    col_count=$(awk 'END{print NR}' "$meta_file")
    if [[ "${#values[@]}" -ne "$col_count" ]]; then
        echo "Error: Expected ${col_count} column(s), got ${#values[@]}." >&2
        return 1
    fi

    local -a final_values=()
    local col_index=0
    local col_name datatype is_pk not_null is_unique default_val

    while IFS=: read -r col_name datatype is_pk not_null is_unique default_val || [[ -n "$col_name" ]]; do
        local val="${values[$col_index]}"

        # 1. Apply DEFAULT if input is empty
        val="$(apply_default "$val" "$default_val")"

        # 2. Check NOT NULL (Primary Key is always NOT NULL)
        if [[ "$not_null" == "1" || "$is_pk" == "1" ]]; then
            if ! validate_not_null "$val"; then
                echo "Error: Column '${col_name}' cannot be empty (NOT NULL)." >&2
                return 1
            fi
        fi

        # 3. Check Datatype
        if ! validate_datatype "$val" "$datatype"; then
            echo "Error: Invalid ${datatype} value '${val}' for column '${col_name}'." >&2
            return 1
        fi

        # 4. Check PRIMARY KEY / UNIQUE
        if [[ "$is_pk" == "1" ]]; then
            if ! validate_primary_key "$data_file" "$col_index" "$val" "$exclude_row"; then
                echo "Error: Duplicate or invalid Primary Key '${val}' for column '${col_name}'." >&2
                return 1
            fi
        elif [[ "$is_unique" == "1" ]]; then
            if ! validate_unique "$data_file" "$col_index" "$val" "$exclude_row"; then
                echo "Error: Value '${val}' already exists for UNIQUE column '${col_name}'." >&2
                return 1
            fi
        fi

        final_values+=("$val")
        ((col_index++))
    done < "$meta_file"

    local joined
    joined=$(IFS="$delim"; printf '%s' "${final_values[*]}")
    printf '%s\n' "$joined"
    return 0
}

# Insert row into a table
# Usage: engine_insert <db_name> <table_name> <val1:val2:...>
engine_insert() {
    local db_name="$1"
    local table_name="$2"
    local row_data="$3"

    local db_path="${DATA_DIR}/${db_name}"
    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ ! -f "$meta_file" || ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist." >&2
        return 1
    fi

    local validated_row
    if ! validated_row="$(engine_validate_row "$meta_file" "$data_file" "$row_data")"; then
        return 1
    fi

    if [[ -s "$data_file" && "$(tail -c 1 "$data_file" | wc -l)" -eq 0 ]]; then
        printf '\n' >> "$data_file"
    fi
    printf '%s\n' "$validated_row" >> "$data_file"
    return 0
}

# Update a row in a table by Primary Key value
# Usage: engine_update <db_name> <table_name> <pk_value> <new_val1:new_val2:...>
engine_update() {
    local db_name="$1"
    local table_name="$2"
    local pk_value="$3"
    local new_row_data="$4"
    local delim="${DELIMITER:-:}"

    local db_path="${DATA_DIR}/${db_name}"
    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ ! -f "$meta_file" || ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist." >&2
        return 1
    fi

    # Find Primary Key column index
    local pk_index=-1
    local idx=0
    local col_name datatype is_pk not_null is_unique default_val
    while IFS=: read -r col_name datatype is_pk not_null is_unique default_val || [[ -n "$col_name" ]]; do
        if [[ "$is_pk" == "1" ]]; then
            pk_index="$idx"
            break
        fi
        ((idx++))
    done < "$meta_file"

    if [[ "$pk_index" -eq -1 ]]; then
        echo "Error: Table '${table_name}' has no Primary Key defined." >&2
        return 1
    fi

    # Locate the matching row number before validating
    local row_num=0
    local found=0
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        ((row_num++))
        local -a fields=()
        IFS="$delim" read -ra fields <<< "${line}${delim}_end_"
        if [[ "${fields[$pk_index]}" == "$pk_value" ]]; then
            found=1
            break
        fi
    done < "$data_file"

    if [[ "$found" -eq 0 ]]; then
        echo "Error: No row found with Primary Key '${pk_value}'." >&2
        return 1
    fi

    # Validate the new row values, skipping row_num for uniqueness checks
    local validated_row
    if ! validated_row="$(engine_validate_row "$meta_file" "$data_file" "$new_row_data" "$row_num")"; then
        return 1
    fi

    # Rewrite .data replacing line number row_num
    local tmp_file
    tmp_file="$(mktemp)"
    local current_row=0

    while IFS= read -r line || [[ -n "$line" ]]; do
        ((current_row++))
        if [[ "$current_row" -eq "$row_num" ]]; then
            printf '%s\n' "$validated_row" >> "$tmp_file"
        else
            printf '%s\n' "$line" >> "$tmp_file"
        fi
    done < "$data_file"

    mv "$tmp_file" "$data_file"
    return 0
}

# Select and pretty-print all rows from a table with column headers
# Usage: engine_select_all <db_name> <table_name>
engine_select_all() {
    local db_name="$1"
    local table_name="$2"
    local delim="${DELIMITER:-:}"

    local db_path="${DATA_DIR}/${db_name}"
    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ ! -f "$meta_file" || ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist." >&2
        return 1
    fi

    # Build header line from .meta column names
    local -a headers=()
    local col_name _rest
    while IFS=: read -r col_name _rest || [[ -n "$col_name" ]]; do
        headers+=("$col_name")
    done < "$meta_file"

    local header_line
    header_line=$(IFS="$delim"; echo "${headers[*]}")
    local pad=""
    local i
    for ((i = 0; i < ${#headers[@]}; i++)); do
        pad="${pad}   "
    done

    echo ""
    echo "# =============================================="
    echo "#${pad}Table: [${table_name}]"
    echo "# =============================================="
    if [[ ! -s "$data_file" ]]; then
        echo "$header_line" | tr "$delim" '\t'
        echo "(0 rows)"
        return 0
    fi

    {
        printf '%s\n' "$header_line"
        printf '%s\n' "${header_line//[^${delim}]/-}"
        awk -F"$delim" -v OFS="$delim" -v ncols="${#headers[@]}" '{
            for (i = 1; i <= ncols; i++) {
                if ($i == "") $i = "NULL"
            }
            print
        }' "$data_file"
    } | sed "s/${delim}/${delim}| /g" | column -t -s "$delim"
}

# Delete a single row by Primary Key value
# Usage: engine_delete_by_pk <db_name> <table_name> <pk_value>
engine_delete_by_pk() {
    local db_name="$1"
    local table_name="$2"
    local pk_value="$3"
    local delim="${DELIMITER:-:}"

    local db_path="${DATA_DIR}/${db_name}"
    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ ! -f "$meta_file" || ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist." >&2
        return 1
    fi

    local pk_index=-1
    local idx=0
    local col_name datatype is_pk _rest
    while IFS=: read -r col_name datatype is_pk _rest || [[ -n "$col_name" ]]; do
        if [[ "$is_pk" == "1" ]]; then
            pk_index="$idx"
            break
        fi
        ((idx++))
    done < "$meta_file"

    if [[ "$pk_index" -eq -1 ]]; then
        echo "Error: Table '${table_name}' has no Primary Key defined." >&2
        return 1
    fi

    local tmp_file
    tmp_file="$(mktemp)"
    local found=0
    local line

    while IFS= read -r line || [[ -n "$line" ]]; do
        local -a fields=()
        IFS="$delim" read -ra fields <<< "${line}${delim}_end_"
        if [[ "${fields[$pk_index]}" == "$pk_value" ]]; then
            found=1
        else
            printf '%s\n' "$line" >> "$tmp_file"
        fi
    done < "$data_file"

    if [[ "$found" -eq 0 ]]; then
        rm -f "$tmp_file"
        echo "Error: No row found with Primary Key '${pk_value}'." >&2
        return 1
    fi

    mv "$tmp_file" "$data_file"
    return 0
}

# Delete all rows from a table
# Usage: engine_delete_all <db_name> <table_name>
engine_delete_all() {
    local db_name="$1"
    local table_name="$2"

    local data_file="${DATA_DIR}/${db_name}/${table_name}.data"
    if [[ ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist." >&2
        return 1
    fi

    : > "$data_file"
    return 0
}