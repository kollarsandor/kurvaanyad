#!/bin/bash

OUTPUT_FILE="hw_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting hardware code from hw/..."

find hw -type f \( -name "*.v" -o -name "*.zig" -o -name "*.tcl" -o -name "*.pcf" \) | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find hw -type f \( -name "*.v" -o -name "*.zig" -o -name "*.tcl" -o -name "*.pcf" \) | wc -l)"
