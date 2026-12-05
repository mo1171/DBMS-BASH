#!/usr/bin/env bash
# ==============================================================================
# lib/validation/validators.sh - Input & Metadata Validation Rules
# ==============================================================================

# Check if an identifier is a reserved SQL/DBMS keyword (case-insensitive)
is_reserved_keyword() {
    case "${1,,}" in
        select|from|where|insert|into|values|update|set|delete|\
        create|drop|alter|table|tables|database|databases|use|show|\
        primary|key|pk|not|null|unique|default|int|integer|str|string|\
        and|or|is|exit|quit|help|true|false)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# Validate database, table, or column identifier name
# Rules: Non-empty, starts with a letter, contains only alphanumeric and underscores,
# and is not a reserved SQL/DBMS keyword.
validate_identifier() {
    local name="$1"
    if [[ -z "$name" ]]; then
        return 1
    fi
    if [[ ! "$name" =~ ^[a-zA-Z][a-zA-Z0-9_]*$ ]]; then
        return 1
    fi
    if is_reserved_keyword "$name"; then
        return 1
    fi
    return 0
}

# Validate that a column datatype name is supported
validate_datatype_name() {
    local type="${1,,}"
    case "$type" in
        int|integer|str|string)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# Validate an integer value
validate_int() {
    local val="$1"
    [[ "$val" =~ ^-?[0-9]+$ ]]
}

# Validate a string value (cannot contain the delimiter or newlines)
validate_str() {
    local val="$1"
    local delim="${DELIMITER:-:}"
    [[ "$val" != *"$delim"* && "$val" != *$'\n'* ]]
}

# Validate a value against a column's datatype
validate_datatype() {
    local val="$1"
    local type="${2,,}"

    if [[ -z "$val" ]]; then
        return 0
    fi

    case "$type" in
        int|integer)
            validate_int "$val"
            return $?
            ;;
        str|string)
            validate_str "$val"
            return $?
            ;;
        *)
            return 1
            ;;
    esac
}

# Apply a default value if input is empty
apply_default() {
    local val="$1"
    local default_val="$2"

    if [[ -z "$val" && -n "$default_val" ]]; then
        printf '%s\n' "$default_val"
    else
        printf '%s\n' "$val"
    fi
}

# Check that value is not empty
validate_not_null() {
    local val="$1"
    [[ -n "$val" ]]
}

# Check that value does not already exist in the column
# Usage: validate_unique <data_file> <col_index> <val> [exclude_row]
validate_unique() {
    local data_file="$1"
    local col_index="$2"
    local val="$3"
    local exclude_row="${4:-0}"
    local delim="${DELIMITER:-:}"

    if [[ -z "$val" || ! -f "$data_file" ]]; then
        return 0
    fi

    local row_num=0
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        ((row_num++))
        if [[ "$row_num" -eq "$exclude_row" ]]; then
            continue
        fi

        local -a fields=()
        IFS="$delim" read -ra fields <<< "${line}${delim}_end_"
        if [[ "${fields[$col_index]}" == "$val" ]]; then
            return 1
        fi
    done < "$data_file"

    return 0
}

# Primary key must be both NOT NULL and UNIQUE
# Usage: validate_primary_key <data_file> <col_index> <val> [exclude_row]
validate_primary_key() {
    local data_file="$1"
    local col_index="$2"
    local val="$3"
    local exclude_row="${4:-0}"

    if ! validate_not_null "$val"; then
        return 1
    fi

    validate_unique "$data_file" "$col_index" "$val" "$exclude_row"
}