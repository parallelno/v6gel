; Native loader table entry. Mapping selects a bank with RAM_DISK_Sx, or is off.
.macro FDD_LOAD_PARAMS(filename, mapping, destination, length)
    .if length < 2 || (length & 1)
        .error "native FDD resource length must be positive and even"
    .endif
            .word filename, destination, length
            .byte mapping
.endmacro