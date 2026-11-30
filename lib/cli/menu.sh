#!/usr/bin/env bash
# ==============================================================================
# lib/cli/menu.sh - Interactive CLI Text Menus
# ==============================================================================

cli_main_menu() {
    local choice
    while true; do
        echo ""
        echo "=========================================="
        echo "           Bash DBMS - Main Menu"
        echo "=========================================="
        echo "1) Create Database"
        echo "2) List Databases"
        echo "3) Connect to Database"
        echo "4) Drop Database"
        echo "5) Exit"
        echo "------------------------------------------"
        read -rp "Enter choice [1-5]: " choice
        choice="$(trim "$choice")"

        case "$choice" in
            1)
                read -rp "Enter database name: " db_name
                db_name="$(trim "$db_name")"
                storage_create_db "$db_name"
                ;;
            2)
                echo "Databases:"
                storage_list_dbs
                ;;
            3)
                read -rp "Enter database name to connect: " db_name
                db_name="$(trim "$db_name")"
                if [[ -d "${DATA_DIR}/${db_name}" ]]; then
                    cli_database_menu "$db_name"
                else
                    echo "Database '${db_name}' does not exist."
                fi
                ;;
            4)
                read -rp "Enter database name to drop: " db_name
                db_name="$(trim "$db_name")"
                storage_drop_db "$db_name"
                ;;
            5)
                echo "Goodbye!"
                break
                ;;
            *)
                echo "Invalid option. Please choose between 1 and 5."
                ;;
        esac
    done
}

cli_database_menu() {
    local db_name="$1"
    local choice
    while true; do
        echo ""
        echo "=========================================="
        echo "   Database: [${db_name}]"
        echo "=========================================="
        echo "1) Create Table"
        echo "2) List Tables"
        echo "3) Drop Table"
        echo "4) Insert into Table"
        echo "5) Select from Table"
        echo "6) Back to Main Menu"
        echo "------------------------------------------"
        read -rp "Enter choice [1-6]: " choice
        choice="$(trim "$choice")"

        case "$choice" in
            1)
                read -rp "Enter table name: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                read -rp "Enter schema (e.g., id:int:pk,name:str): " schema
                storage_create_table "$db_name" "$tbl_name" "$schema"
                ;;
            2)
                echo "Tables in ${db_name}:"
                storage_list_tables "$db_name"
                ;;
            3)
                read -rp "Enter table name to drop: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                storage_drop_table "$db_name" "$tbl_name"
                ;;
            4)
                read -rp "Enter table name: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                read -rp "Enter record values separated by '${DELIMITER}': " record
                engine_insert "$db_name" "$tbl_name" "$record"
                ;;
            5)
                read -rp "Enter table name: " tbl_name
                tbl_name="$(trim "$tbl_name")"
                echo "Records in ${tbl_name}:"
                engine_select_all "$db_name" "$tbl_name"
                ;;
            6)
                break
                ;;
            *)
                echo "Invalid option. Please choose between 1 and 6."
                ;;
        esac
    done
}