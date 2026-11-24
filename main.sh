#!/usr/bin/env bash

if [ ! -d "./data" ]; then
    mkdir -p ./data
fi

if [ -f "./config/settings.conf" ]; then
    source ./config/settings.conf
fi

for file in ./lib/*/*.sh; do
    if [ -f "$file" ]; then
        source "$file"
    fi
done

if [ "$1" == "--check-env" ]; then
    bash ./check_env.sh
    exit 0
fi

if [ "$1" == "-h" ] || [ "$1" == "--help" ]; then
    echo "Usage: ./main.sh"
    exit 0
fi

while true; do
    echo ""
    echo "================================="
    echo "       Bash DBMS - Main Menu     "
    echo "================================="
    echo "1. Create Database"
    echo "2. List Databases"
    echo "3. Connect To Database"
    echo "4. Drop Database"
    echo "5. Exit"
    echo "================================="
    read -p "Enter your choice [1-5]: " choice

    case $choice in
        1)
            echo "Create Database"
            ;;
        2)
            echo "List Databases"
            ;;
        3)
            echo "Connect To Database"
            ;;
        4)
            echo "Drop Database"
            ;;
        5)
            echo "Goodbye!"
            exit 0
            ;;
        *)
            echo "Invalid option"
            ;;
    esac
done
