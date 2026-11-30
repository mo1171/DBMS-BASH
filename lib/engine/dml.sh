#!/usr/bin/env bash
# ==============================================================================
# lib/engine/dml.sh - Core Query and Row Operations (DML)
# ==============================================================================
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

    # Append row
    echo "$row_data" >> "$data_file"
    return 0
}

# Select rows from a table
# Usage: engine_select_all <db_name> <table_name>
engine_select_all() {
    local db_name="$1"
    local table_name="$2"

    local data_file="${DATA_DIR}/${db_name}/${table_name}.data"
    if [[ ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist." >&2
        return 1
    fi

    cat "$data_file"
}

# Delete rows from a table
# Usage: engine_delete_all <db_name> <table_name>
engine_delete_all() {
    local db_name="$1"
    local table_name="$2"

    local data_file="${DATA_DIR}/${db_name}/${table_name}.data"
    if [[ ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist." >&2
        return 1
    fi
## use to delete all rows in a table by overwriting the data file with an empty string
    : > "$data_file"
    return 0
}
