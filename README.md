# Bash DBMS (`DBMS-BASH`)

A modular, file-based Database Management System written in **Bash (4+)** featuring strict schema & constraint enforcement, three interchangeable front-door interfaces (**Interactive CLI**, **SQL Console**, and **Zenity GUI**), and a shared UI-agnostic storage/DML engine.

---

## Architecture Overview

```text
  ┌──────────────────┐   ┌──────────────────┐   ┌──────────────────────┐
  │   CLI Front Door │   │   SQL Front Door │   │    GUI Front Door    │
  │  lib/cli/menu.sh │   │lib/sql/sql_parser│   │lib/gui/zenity_menu.sh│
  └────────┬─────────┘   └────────┬─────────┘   └──────────┬───────────┘
           │                      │                        │
           └──────────────────────┼────────────────────────┘
                                  ▼
         ┌─────────────────────────────────────────────────┐
         │         Shared Engine, Storage & Validation     │
         │  - lib/storage/database.sh & table.sh (DDL)     │
         │  - lib/engine/dml.sh (Row validation & DML)     │
         │  - lib/validation/validators.sh                 │
         │  - lib/core/helpers.sh                          │
         └─────────────────────────────────────────────────┘
```

- **Storage Layout:** Each database is a directory under `DATA_DIR` (`./data/<db>`). Each table consists of `<table_name>.meta` (`col_name:datatype:is_pk:not_null:is_unique:default_val`) and `<table_name>.data` (delimiter-separated rows).
- **Supported Datatypes & Constraints:** `int`/`integer`, `str`/`string` (case-insensitive), `PRIMARY KEY`, `NOT NULL`, `UNIQUE`, and `DEFAULT`, plus `NULL`/`null` normalization and `NULL` display on `SELECT`.

---

## Quick Start

```bash
./main.sh          # Launch Interactive CLI (default)
./main.sh --cli    # Launch Interactive CLI (-c)
./main.sh --sql    # Launch Interactive SQL Console (-s)
./main.sh --gui    # Launch Zenity Graphical Interface (-g, requires zenity)
./main.sh --help   # Show usage and active configuration (-h)
```

---

## Allowed Operations by Mode

### 1. Interactive CLI (`./main.sh` or `./main.sh --cli`)
- **Main Menu:** Create Database, List Databases, Connect to Database, Drop Database, Exit (`Ctrl+D` also exits cleanly).
- **Database Menu:**
  - **Create Table:** Guided column-by-column wizard for datatypes (`int`/`str`), single Primary Key, `NOT NULL`, `UNIQUE`, and `DEFAULT` values (blocks duplicate columns and invalid defaults).
  - **List Tables / Drop Table:** View or remove tables in the connected database.
  - **Insert into Table:** Per-column prompts showing constraint tags; accepts `NULL`/`null` as empty (`""`).
  - **Select from Table:** Displays all rows in an aligned terminal table, rendering empty values as `NULL`.
  - **Delete from Table:** Delete a single row by Primary Key or delete all rows.
  - **Update Table:** Update a row by Primary Key with `$DELIMITER`-separated values; accepts `NULL`/`null` as empty (`""`).

### 2. SQL Console (`./main.sh --sql`)
- **Database & Table DDL:** `CREATE DATABASE`, `SHOW DATABASES`, `USE`, `DROP DATABASE`, `CREATE TABLE` (`PK`/`PRIMARY KEY`, `NOT NULL`, `UNIQUE`, `DEFAULT`), `SHOW TABLES`, `DROP TABLE`.
- **DML & Queries:**
  - `INSERT INTO <table> VALUES (<v1>, <v2>, ...);`
  - `SELECT * | <col1, col2, ...> FROM <table> [WHERE <col> = <val>];` (shows empty values as `NULL`).
  - `UPDATE <table> SET <col1>=<v1>, ... WHERE <pk_col>=<pk_val>;`
  - `DELETE FROM <table> [WHERE <pk_col> = <pk_val>];`
- **Console Features:** Multi-line queries terminated by `;`, quote-safe handling of `,` and `;` inside `'...'` / `"..."`, unquoted `NULL`/`null` treated as `""`, `HELP;`, `EXIT;` / `QUIT;`, **`Ctrl+G`** to clear the current query buffer, and `Ctrl+D` to exit.

### 3. Zenity GUI (`./main.sh --gui`)
- **Graphical Main Menu:** Create Database, List Databases, Connect to Database, Drop Database, Exit.
- **Graphical Database Menu:**
  - **Create Table:** Entry, radiolist, and question dialogs for schema & constraints (validates identifiers, duplicate columns, and `DEFAULT` datatypes).
  - **List Tables / Drop Table:** View or drop tables via Zenity info/entry dialogs.
  - **Insert into Table:** Per-column Zenity entry dialogs with constraint hints and `NULL`/`null` normalization.
  - **Select from Table:** Displays formatted table records in a monospace `--text-info` window with `NULL` displayed for empty fields.
  - **Delete from Table:** Choose between deleting a row by Primary Key or deleting all rows.
  - **Update Table:** Update a row by Primary Key with `$DELIMITER`-separated values and `NULL`/`null` normalization.

---

## Module & Function Reference (Logic & Callers)

### 1. Entry Point — `main.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `show_help` | Prints CLI usage flags (`-c`, `-g`, `-s`, `-h`), active `settings.conf` path, and resolved `DATA_DIR`. | `main` (`-h` / `--help`) |
| `load_libraries` | Dynamically sources all `*.sh` modules in load order: `core`, `validation`, `storage`, `engine`, `cli`, `gui`, `sql`. | `main` |
| `main` | Parses single CLI mode flag, resolves `DATA_DIR` to an absolute path, loads libraries via `load_libraries`, and dispatches to `cli_main_menu`, `gui_main_menu`, or `sql_console`. | Script entry point |

---

### 2. Core Utilities — `lib/core/helpers.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `trim` | Strips leading and trailing spaces/tabs using parameter expansion and outputs safely via `printf '%s\n'` (prevents `-n`/`-e` flag corruption). | `cli_main_menu`, `cli_create_table_prompt`, `cli_database_menu`, `gui_main_menu`, `gui_create_table_prompt`, `gui_database_menu`, `sql_console`, `sql_unquote`, `sql_handle_create_table`, `sql_handle_select`, `sql_execute` |
| `normalize_null` | Converts any case of `NULL` (`null`, `NULL`, `Null`) to an empty string `""` while preserving all other values verbatim. | `normalize_delimited_nulls`, `cli_insert_prompt`, `gui_insert_prompt` |
| `normalize_delimited_nulls` | Splits a `$DELIMITER`-separated record (preserving trailing empty fields), runs `normalize_null` on each field, and rejoins with `$DELIMITER`. | `cli_database_menu` (Update), `gui_database_menu` (Update) |

---

### 3. Validation Rules — `lib/validation/validators.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `is_reserved_keyword` | Checks (case-insensitively) whether a name matches reserved SQL/DBMS keywords (`select`, `from`, `where`, `table`, `database`, `null`, `int`, `str`, `primary`, `key`, `and`, `or`, etc.). | `validate_identifier` |
| `validate_identifier` | Rejects empty strings, names not matching `^[a-zA-Z][a-zA-Z0-9_]*$` (blocks `.`, `..`, `/`, spaces, leading digits), and reserved keywords via `is_reserved_keyword`. | `storage_create_db`, `storage_drop_db`, `storage_create_table`, `storage_list_tables`, `storage_drop_table`, `cli_main_menu`, `cli_create_table_prompt`, `gui_main_menu`, `gui_create_table_prompt`, `sql_handle_create_table`, `sql_execute` (`USE`) |
| `validate_datatype_name` | Accepts `int`, `integer`, `str`, and `string` (case-insensitive); rejects all others. | `storage_create_table`, `cli_create_table_prompt`, `sql_handle_create_table` |
| `validate_int` | Verifies a value matches `^-?[0-9]+$`. | `validate_datatype` |
| `validate_str` | Verifies a string contains neither `$DELIMITER` nor embedded newline characters (`\n`). | `validate_datatype` |
| `validate_datatype` | Skips empty values (handled by `NOT NULL`); otherwise dispatches to `validate_int` or `validate_str` based on column type. | `engine_validate_row`, `storage_create_table` (`DEFAULT`), `cli_create_table_prompt` (`DEFAULT`), `gui_create_table_prompt` (`DEFAULT`) |
| `apply_default` | Returns `default_val` via `printf '%s\n'` when input `val` is empty and a default is configured; otherwise returns `val`. | `engine_validate_row` |
| `validate_not_null` | Returns success only when `val` is non-empty (`[[ -n "$val" ]]`). | `engine_validate_row`, `validate_primary_key` |
| `validate_unique` | Scans `.data` row-by-row (ignoring empty values and optional `exclude_row` during updates) to ensure no duplicate value exists at `col_index`. | `engine_validate_row`, `validate_primary_key` |
| `validate_primary_key` | Enforces both `validate_not_null` and `validate_unique` on the Primary Key column. | `engine_validate_row` |

---

### 4. Storage DDL — `lib/storage/database.sh` & `lib/storage/table.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `storage_create_db` | Validates identifier, ensures `<DATA_DIR>/<db>` does not exist, and creates the database directory. | `cli_main_menu`, `gui_main_menu`, `sql_execute` |
| `storage_list_dbs` | Outputs sorted database directory names from `DATA_DIR` (one per line, no UI headers). | `cli_main_menu`, `gui_main_menu`, `sql_execute` |
| `storage_drop_db` | Validates identifier (blocks traversal), checks existence, and safely runs `rm -rf -- <DATA_DIR>/<db>`. | `cli_main_menu`, `gui_main_menu`, `sql_execute` |
| `storage_create_table` | Validates DB/table identifiers and every `.meta` line (column names, no duplicates, valid datatypes, at most 1 PK, valid `DEFAULT`); writes `.meta` and `.data` with I/O error checks and rollback on `touch` failure. | `cli_create_table_prompt`, `gui_create_table_prompt`, `sql_handle_create_table` |
| `storage_list_tables` | Validates `db_name`, verifies directory existence, and lists sorted `.meta` basenames. | `cli_database_menu`, `gui_database_menu`, `sql_execute` |
| `storage_drop_table` | Validates both `db_name` and `table_name`, verifies existence, and deletes `.meta` and `.data` with error checking. | `cli_database_menu`, `gui_database_menu`, `sql_execute` |

---

### 5. DML Engine — `lib/engine/dml.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `engine_validate_row` | Splits row data preserving trailing empty fields, counts `.meta` columns via `awk 'END{print NR}'` (safe without trailing `\n`), applies `DEFAULT`, and enforces `NOT NULL`, datatype, `PRIMARY KEY`, and `UNIQUE` rules; outputs validated row via `printf`. | `engine_insert`, `engine_update` |
| `engine_insert` | Verifies table existence, validates row via `engine_validate_row`, ensures `.data` ends with `\n` before appending, and appends the row. | `cli_insert_prompt`, `gui_insert_prompt`, `sql_handle_insert` |
| `engine_update` | Locates the PK column index and target row number, validates the replacement row with `exclude_row=$row_num` (so a row can keep its own PK/UNIQUE values), and atomically rewrites `.data` via `mktemp`. | `cli_database_menu`, `gui_database_menu`, `sql_handle_update` |
| `engine_select_all` | Reads column headers from `.meta`, replaces empty fields with `NULL` via `awk`, and formats aligned table output with `sed` and `column -t`. | `cli_database_menu`, `gui_database_menu`, `sql_handle_select` (`SELECT *`) |
| `engine_delete_by_pk` | Finds PK column index, filters out matching row into a temp file, returns an error if not found, and atomically replaces `.data`. | `cli_database_menu`, `gui_database_menu`, `sql_handle_delete` |
| `engine_delete_all` | Verifies `.data` exists and truncates all rows (`: > "$data_file"`). | `cli_database_menu`, `gui_database_menu`, `sql_handle_delete` |

---

### 6. Interactive CLI — `lib/cli/menu.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `cli_pause` | Waits for Enter before returning to the menu. | `cli_main_menu`, `cli_database_menu` |
| `cli_main_menu` | Displays the 5-option database menu, handles EOF (`Ctrl+D`) exit, validates DB names on Connect, and delegates to `storage_*` / `cli_database_menu`. | `main` (`--cli`) |
| `cli_create_table_prompt` | Guided wizard collecting table name, column count, column names (rejecting duplicates), `int`/`str` types, single PK, `NOT NULL`, `UNIQUE`, and validated `DEFAULT` values. | `cli_database_menu` |
| `cli_insert_prompt` | Reads `.meta` schema, prompts column-by-column with constraint tags, normalizes `NULL`/`null` via `normalize_null`, and calls `engine_insert`. | `cli_database_menu` |
| `cli_database_menu` | Displays the 8-option table menu for the connected DB, normalizes `NULL` in `Update Table`, and delegates all operations to `storage_*` and `engine_*`. | `cli_main_menu` |

---

### 7. Zenity GUI — `lib/gui/zenity_menu.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `gui_main_menu` | Checks `zenity` availability and presents the 5-option graphical main menu, validating DB identifiers on Connect and delegating to `storage_*` / `gui_database_menu`. | `main` (`--gui`) |
| `gui_create_table_prompt` | Collects table schema via Zenity entry/radiolist/question dialogs, rejects duplicate columns and invalid `DEFAULT` values, and calls `storage_create_table`. | `gui_database_menu` |
| `gui_insert_prompt` | Prompts column-by-column with constraint hints, normalizes `NULL`/`null` via `normalize_null`, and submits to `engine_insert`. | `gui_database_menu` |
| `gui_database_menu` | Presents the 8-option graphical table menu, displays `SELECT` output in monospace `--text-info`, normalizes `NULL` on Update, and delegates to `storage_*` / `engine_*`. | `gui_main_menu` |

---

### 8. SQL Console — `lib/sql/sql_parser.sh`
| Function | Logic Implementation | Used By |
|---|---|---|
| `sql_mask_quotes` | Replaces `'...'` and `"..."` literals with `__SQLQ_<idx>__` placeholders in `SQL_QUOTED_STRINGS` and detects unclosed quotes. | `sql_console` |
| `sql_unquote` | Resolves `__SQLQ_<idx>__` placeholders, raw quoted strings, integers, and unquoted `NULL`/`null` (converted to `""`); rejects unquoted strings. | `sql_handle_create_table`, `sql_handle_insert`, `sql_handle_select`, `sql_handle_update`, `sql_handle_delete` |
| `sql_print_help` | Prints supported SQL syntax reference. | `sql_execute` (`HELP`) |
| `sql_console` | Runs the interactive SQL REPL using `read -e -rp` (Readline) with `Ctrl+G` bound via `bind -x` to clear the multi-line query buffer, accumulates lines until `;`, masks quotes, and dispatches to `sql_execute`. | `main` (`--sql`) |
| `sql_handle_create_table` | Parses `CREATE TABLE tbl (col type [PK|PRIMARY KEY] [NOT NULL] [UNIQUE] [DEFAULT val], ...)`, builds `.meta` lines, and calls `storage_create_table`. | `sql_execute` |
| `sql_handle_insert` | Parses `INSERT INTO tbl VALUES (...)`, unquotes literals via `sql_unquote`, joins with `$DELIMITER`, and calls `engine_insert`. | `sql_execute` |
| `sql_print_projection` | Filters rows (if `WHERE` is set), projects requested columns, replaces empty fields with `NULL`, and prints an `awk`-aligned table. | `sql_handle_select` |
| `sql_handle_select` | Parses `SELECT * | col1, col2 FROM tbl [WHERE col = val]`; fast-paths `SELECT *` without `WHERE` to `engine_select_all`, or resolves column indices for `sql_print_projection`. | `sql_execute` |
| `sql_handle_update` | Parses `UPDATE tbl SET c1=v1, ... WHERE pk=val`, verifies `WHERE` targets the PK column, merges updated fields into the existing row, and calls `engine_update`. | `sql_execute` |
| `sql_handle_delete` | Parses `DELETE FROM tbl` or `DELETE FROM tbl WHERE pk=val` and delegates to `engine_delete_all` or `engine_delete_by_pk`. | `sql_execute` |
| `sql_execute` | Routes single SQL statements (`HELP`, `SHOW DATABASES`, `SHOW TABLES`, `USE` with `validate_identifier`, `CREATE`/`DROP`, `INSERT`, `SELECT`, `UPDATE`, `DELETE`) to the appropriate handler. | `sql_console` |