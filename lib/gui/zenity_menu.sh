#!/usr/bin/env bash

gui_main_menu() {
    if ! command -v zenity &>/dev/null; then
        echo "Error: Zenity is not available." >&2
        return 1
    fi

    while true; do
        local choice
        choice=$(zenity --list --title="Bash DBMS - Main Menu" \
            --column="Option" --column="Description" \
            "1" "Create Database" \
            "2" "List Databases" \
            "3" "Connect to Database" \
            "4" "Drop Database" \
            "5" "Exit" \
            --height=320 --width=400 2>/dev/null)

        case "$choice" in
            1)
                local db_name
                db_name=$(zenity --entry --title="Create Database" --text="Enter Database Name:" 2>/dev/null)
                if [[ -n "$db_name" ]]; then
                    if storage_create_db "$db_name"; then
                        zenity --info --title="Success" --text="Database '${db_name}' created successfully!" 2>/dev/null
                    else
                        zenity --error --title="Error" --text="Failed to create database '${db_name}'." 2>/dev/null
                    fi
                fi
                ;;
            2)
                local dbs
                dbs=$(storage_list_dbs)
                zenity --info --title="Databases" --text="Existing Databases:\n\n${dbs:-None}" 2>/dev/null
                ;;
            3)
                local db_name
                db_name=$(zenity --entry --title="Connect Database" --text="Enter Database Name to Connect:" 2>/dev/null)
                if [[ -n "$db_name" && -d "${DATA_DIR}/${db_name}" ]]; then
                    gui_database_menu "$db_name"
                else
                    zenity --error --title="Error" --text="Database '${db_name}' not found." 2>/dev/null
                fi
                ;;
            4)
                local db_name
                db_name=$(zenity --entry --title="Drop Database" --text="Enter Database Name to Drop:" 2>/dev/null)
                if [[ -n "$db_name" ]]; then
                    if storage_drop_db "$db_name"; then
                        zenity --info --title="Success" --text="Database '${db_name}' dropped!" 2>/dev/null
                    else
                        zenity --error --title="Error" --text="Failed to drop database '${db_name}'." 2>/dev/null
                    fi
                fi
                ;;
            5|"")
                break
                ;;
        esac
    done
}

gui_database_menu() {
    local db_name="$1"
    # Placeholder for database-level Zenity operations (table menu)
    zenity --info --title="Database: ${db_name}" --text="Connected to database '${db_name}'." 2>/dev/null
}

