#!/bin/bash

OUTPUT_FILE="viper_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting Viper code from src/verification/viper..."

find src/verification/viper -type f -name "*.vpr" | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find src/verification/viper -type f -name "*.vpr" | wc -l)"
