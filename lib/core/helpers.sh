#!/usr/bin/env bash
# ==============================================================================
# lib/core/helpers.sh - General Purpose Utility Functions
# ==============================================================================

# Strip leading and trailing spaces/tabs from a string
# Usage: trim <string>
trim() {
    local str="$1"

    # Remove leading spaces and tabs
    while [[ "$str" == " "* || "$str" == $'\t'* ]]; do
        str="${str:1}"
    done

    # Remove trailing spaces and tabs
    while [[ "$str" == *" " || "$str" == *$'\t' ]]; do
        str="${str:0:${#str}-1}"
    done

    printf '%s\n' "$str"
}

# Normalize case-insensitive NULL to empty string
normalize_null() {
    local val="$1"
    if [[ "${val^^}" == "NULL" ]]; then
        printf '%s\n' ""
    else
        printf '%s\n' "$val"
    fi
}

# Normalize case-insensitive NULL fields in a delimited record
normalize_delimited_nulls() {
    local record="$1"
    local delim="${DELIMITER:-:}"
    local -a fields=() norm_fields=()
    IFS="$delim" read -ra fields <<< "${record}${delim}_end_"
    unset 'fields[-1]'
    local f
    for f in "${fields[@]}"; do
        norm_fields+=("$(normalize_null "$f")")
    done
    (IFS="$delim"; printf '%s' "${norm_fields[*]}")
}