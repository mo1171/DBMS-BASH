#!/usr/bin/env bash
# ==============================================================================
# lib/storage/table.sh - Table DDL Operations & Metadata Handling
# ==============================================================================

# Create a table with its .meta schema and empty .data file
# Usage: storage_create_table <db_name> <table_name> <meta_lines>
storage_create_table() {
    local db_name="$1"
    local table_name="$2"
    local meta_lines="$3"

    local db_path="${DATA_DIR}/${db_name}"
    if ! validate_identifier "$db_name" || [[ ! -d "$db_path" ]]; then
        echo "Error: Database '${db_name}' does not exist." >&2
        return 1
    fi

    if ! validate_identifier "$table_name"; then
        echo "Error: Invalid table name '${table_name}'." >&2
        return 1
    fi

    if [[ -z "$meta_lines" ]]; then
        echo "Error: Table schema cannot be empty." >&2
        return 1
    fi

    # Validate every column line in meta_lines
    local -A seen_cols=()
    local pk_count=0
    local col_name col_type is_pk _not_null _is_unique default_val
    while IFS=: read -r col_name col_type is_pk _not_null _is_unique default_val || [[ -n "$col_name" ]]; do
        if ! validate_identifier "$col_name"; then
            echo "Error: Invalid column name '${col_name}'." >&2
            return 1
        fi
      if [[ -n "${seen_cols[$col_name]:-}" ]]; then
            echo "Error: Duplicate column name '${col_name}'." >&2
            return 1
        fi
        seen_cols["$col_name"]=1

        if ! validate_datatype_name "$col_type"; then
            echo "Error: Unsupported datatype '${col_type}' for column '${col_name}'." >&2
            return 1
        fi

        if [[ "$is_pk" == "1" ]]; then
            ((pk_count++))
            if [[ "$pk_count" -gt 1 ]]; then
                echo "Error: Table cannot have more than one Primary Key." >&2
                return 1
            fi
        fi

        if [[ -n "$default_val" ]] && ! validate_datatype "$default_val" "$col_type"; then
            echo "Error: Invalid default value '${default_val}' for ${col_type} column '${col_name}'." >&2
            return 1
        fi
    done <<< "$meta_lines"

    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ -f "$meta_file" || -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' already exists in '${db_name}'." >&2
        return 1
    fi

    if ! printf '%s\n' "$meta_lines" > "$meta_file"; then
        echo "Error: Failed to create metadata file." >&2
        return 1
    fi

    if ! touch "$data_file"; then
        rm -f "$meta_file"
        echo "Error: Failed to create data file." >&2
        return 1
    fi

    echo "Table '${table_name}' created successfully."
    return 0
}

# List all tables in a database
# Usage: storage_list_tables <db_name>
storage_list_tables() {
    local db_name="$1"

    if ! validate_identifier "$db_name"; then
        echo "Error: Invalid database name '${db_name}'." >&2
        return 1
    fi

    local db_path="${DATA_DIR}/${db_name}"
    if ! validate_identifier "$db_name" || [[ ! -d "$db_path" ]]; then
        echo "Error: Database '${db_name}' does not exist." >&2
        return 1
    fi

    find "$db_path" -maxdepth 1 -name "*.meta" -exec basename {} .meta \; | sort
}

# Drop a table (.meta and .data)
# Usage: storage_drop_table <db_name> <table_name>
storage_drop_table() {
    local db_name="$1"
    local table_name="$2"

    if ! validate_identifier "$db_name" || ! validate_identifier "$table_name"; then
        echo "Error: Invalid database or table name." >&2
        return 1
    fi

    local db_path="${DATA_DIR}/${db_name}"

    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ ! -f "$meta_file" && ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist in '${db_name}'." >&2
        return 1
    fi

    if ! rm -f "$meta_file" "$data_file"; then
        echo "Error: Failed to drop table '${table_name}'." >&2
        return 1
    fi
    echo "Table '${table_name}' dropped successfully."
    return 0
}
