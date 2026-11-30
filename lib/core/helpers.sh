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

    echo "$str"
}