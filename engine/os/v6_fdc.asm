; Vector-06c WD1793 controller ports and floppy geometry.
FDC_DATA = 0x18
FDC_SECTOR = 0x19
FDC_COMMAND = 0x1b
FDC_SYSTEM = 0x1c
FDD_SECTOR_LEN = 1024
FDD_DIRECTORY_SECTOR = 40

; BC = zero-based linear sector, HL = 1024-byte destination. Carry on error.
; Clobbers all registers. Interrupt state is unchanged. On real hardware an
; interrupt may delay a byte transfer; retry a sector if the controller reports
; lost data instead of globally disabling interrupts.
fdc_read_sector:
            push b
            push h
            call @read
            pop h
            pop b
            rnc
            push b
            push h
            call @read
            pop h
            pop b
            ret
@read:
            mvi a, 0xd0
            out FDC_COMMAND
            ; Divide the linear index by 5: quotient = surface, remainder = sector-1.
            mvi d, 0
@divide:
            mov a, b
            ora a
            jnz @subtract
            mov a, c
            cpi 5
            jc @chs
@subtract:
            mov a, c
            sui 5
            mov c, a
            jnc @quotient
            dcr b
@quotient:
            inr d
            jmp @divide
@chs:
            inr a
            out FDC_SECTOR
            mov a, d
            rrc
            mov e, a
            mvi a, 0x3c ; drive A, side 0 (inverted side bit)
            jnc @select
            mvi a, 0x38 ; drive A, side 1
@select:
            out FDC_SYSTEM
            mov a, e
            ani 0x7f
            out FDC_DATA
            mvi a, 0x18 ; seek, load head
            out FDC_COMMAND
            call @wait
            rc
            ani 0x98 ; not ready / seek error / CRC error
            jnz @error
            mvi a, 0x80 ; read one sector
            out FDC_COMMAND
            lxi b, FDD_SECTOR_LEN
@byte:
            lxi d, 0
@poll:
            in FDC_SYSTEM
            ani 0xc0 ; DRQ or completion IRQ
            jnz @ready
            dcx d
            mov a, d
            ora e
            jnz @poll
            jmp @error
@ready:
            ani 0x40
            jz @error ; controller completed before supplying all bytes
            in FDC_DATA
            mov m, a
            inx h
            dcx b
            mov a, b
            ora c
            jnz @byte
            call @wait
            rc
            ani 0x9c ; not ready / record not found / CRC / lost data
            rz
@error:
            mvi a, 0xd0
            out FDC_COMMAND
            stc
            ret
@wait:
            lxi d, 0
@busy:
            in FDC_COMMAND
            rrc
            jnc @idle
            dcx d
            mov a, d
            ora e
            jnz @busy
            stc
            ret
@idle:
            rlc
            ora a
            ret