#!/usr/bin/env bash

storage_create_table() {
    local db_name="$1"
    local table_name="$2"
    local meta_spec="$3"

    local db_path="${DATA_DIR}/${db_name}"
    if [[ ! -d "$db_path" ]]; then
        echo "Error: Database '${db_name}' does not exist." >&2
        return 1
    fi

    if ! validate_identifier "$table_name"; then
        echo "Error: Invalid table name '${table_name}'." >&2
        return 1
    fi

    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ -f "$meta_file" || -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' already exists in database '${db_name}'." >&2
        return 1
    fi

    echo "$meta_spec" > "$meta_file"
    touch "$data_file"
    log_info "Created table: ${db_name}.${table_name}"
    return 0
}


storage_list_tables() {
    local db_name="$1"
    local db_path="${DATA_DIR}/${db_name}"

    if [[ ! -d "$db_path" ]]; then
        echo "Error: Database '${db_name}' does not exist." >&2
        return 1
    fi

    find "$db_path" -maxdepth 1 -name "*.meta" -exec basename {} .meta \; | sort
}


storage_drop_table() {
    local db_name="$1"
    local table_name="$2"
    local db_path="${DATA_DIR}/${db_name}"

    local meta_file="${db_path}/${table_name}.meta"
    local data_file="${db_path}/${table_name}.data"

    if [[ ! -f "$meta_file" && ! -f "$data_file" ]]; then
        echo "Error: Table '${table_name}' does not exist in database '${db_name}'." >&2
        return 1
    fi

    rm -f "$meta_file" "$data_file"
    log_info "Dropped table: ${db_name}.${table_name}"
    return 0
}
