#!/bin/bash

mkdir -p logs

# Use ASCII control characters as delimiters (very unlikely to appear in logs)
# ASCII 0x1E (Record Separator) and 0x1F (Unit Separator)
RS=$'\x1E'  # Record separator
US=$'\x1F'  # Unit separator

clickhouse local -q "
WITH failed_packages AS (
    SELECT
        name,
        compiler,
        log
    FROM file('dbd126f1b3e13b70b1010ac087a896c6f0d80bc5.parquet')
    WHERE status = 'failure'
      AND (name, compiler) IN (
        SELECT
            new_data.name,
            new_data.compiler
        FROM file('dbd126f1b3e13b70b1010ac087a896c6f0d80bc5.parquet') new_data
        INNER JOIN file('9d41c151d08f6a0b20af7d27883e0429039ccd6e.parquet') old_data
            ON new_data.name = old_data.name
            AND new_data.compiler = old_data.compiler
        WHERE new_data.status = 'failure'
          AND old_data.status = 'success'
      )
)
SELECT
    name || char(31) || compiler || char(31) || log || char(30)
FROM failed_packages
ORDER BY name, compiler
" --format TSVRaw | {
    # Process the stream using proper record separation
    while IFS="$US" read -r -d "$RS" name compiler log; do
        # Skip empty records
        [[ -z "$name" ]] && continue

        # Trim whitespace using bash parameter expansion
        name=${name#"${name%%[![:space:]]*}"}    # Remove leading whitespace
        name=${name%"${name##*[![:space:]]}"}    # Remove trailing whitespace
        compiler=${compiler#"${compiler%%[![:space:]]*}"}
        compiler=${compiler%"${compiler##*[![:space:]]}"}

        # Create filename (keep original dots in this version)
        filename="logs/${name}-${compiler}.log"

        # Write log content to file
        printf '%s' "$log" > "$filename"

        echo "Created: $filename"
    done
}
