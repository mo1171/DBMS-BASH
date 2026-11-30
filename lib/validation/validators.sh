#!/usr/bin/env bash
# ==============================================================================
# lib/validation/validators.sh - Input & Metadata Validation Rules
# ==============================================================================


# Validate database or table identifier name
# Rules: Non-empty, starts with a letter, contains only alphanumeric and underscores
validate_identifier() {
    local name="$1"
    if [[ -z "$name" ]]; then
        return 1
    fi
    if [[ ! "$name" =~ ^[a-zA-Z][a-zA-Z0-9_]*$ ]]; then
        return 1
    fi
    return 0
}

