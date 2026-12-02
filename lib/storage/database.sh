  #!/usr/bin/env bash

storage_create_db() {
    local db_name="$1"

    if ! validate_identifier "$db_name"; then
        echo "Error: Invalid database name '${db_name}'." >&2
        return 1
    fi

    local db_path="${DATA_DIR}/${db_name}"

    if [[ -d "$db_path" ]]; then
        echo "Error: Database '${db_name}' already exists." >&2
        return 1
    fi

    if ! mkdir -p "$db_path"; then
        echo "Error: Failed to create database." >&2
        return 1
    fi
    echo "Database '${db_name}' has been created successfully."

    return 0
}


storage_list_dbs() {
    local databases=""

    if [[ -d "$DATA_DIR" ]]; then
        databases=$(find "$DATA_DIR" -mindepth 1 -maxdepth 1 -type d -printf "%f\n")
    fi

    if [[ -z "$databases" ]]; then
        echo "There are no current databases."
    else
        echo "Current databases :"
        echo "$databases"
    fi

    return 0
}

storage_drop_db() {
    local db_name="$1"

    if ! validate_identifier "$db_name"; then
        echo "Error: Invalid database name '${db_name}'." >&2
        return 1
    fi

    local db_path="${DATA_DIR}/${db_name}"

    if [[ ! -d "$db_path" ]]; then
        echo "Error: Database '${db_name}' does not exist." >&2
        return 1
    fi

    if ! rm -rf -- "$db_path"; then
        echo "Error: Failed to drop database." >&2
        return 1
    fi

    echo "Database '${db_name}' has been deleted successfully."
    return 0
}
