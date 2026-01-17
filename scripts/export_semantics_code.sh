#!/bin/bash

OUTPUT_FILE="semantics_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting semantics code from src/verification/semantics..."

find src/verification/semantics -type f \( -name "*.agda" -o -name "*.thy" -o -name "*.vpr" -o -name "*.pml" -o -name "*.lean" -o -name "*.tla" \) | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find src/verification/semantics -type f \( -name "*.agda" -o -name "*.thy" -o -name "*.vpr" -o -name "*.pml" -o -name "*.lean" -o -name "*.tla" \) | wc -l)"
