.include "v6_fdc.asm"
.global fdd_load, fdd_load_files

; Read-only MicroDOS filesystem. No BDOS calls or changes to interrupt state.
; fdd_load_files: HL = FDD_LOAD_PARAMS list, E = entry count (zero allowed).
; fdd_load: HL = one FDD_LOAD_PARAMS entry.
; Both return carry on failure. Non-reentrant; don't call from an interrupt.
; Enter with the RAM disk unmapped. Destination must fit the selected RAM-disk
; bank's $8000..$FFFF window, or be ordinary RAM if mapping is off.
fdd_load_files:
            mov a, e
            ora a
            rz
@next:
            push d
            push h
            call fdd_load
            pop h
            pop d
            rc
            lxi b, 7
            dad b
            dcr e
            jnz @next
            ora a
            ret

fdd_load:
            mov e, m
            inx h
            mov d, m
            inx h
            xchg
            shld fdd_name
            xchg
            mov e, m
            inx h
            mov d, m
            inx h
            xchg
            shld fdd_destination
            xchg
            mov e, m
            inx h
            mov d, m
            inx h
            mov a, m
            sta fdd_mapping
            xchg
            shld fdd_remaining

            ; Refresh the directory on every call so disk changes are visible.
            lxi b, FDD_DIRECTORY_SECTOR
            lxi h, fdd_directory
@directory:
            call fdc_read_sector
            rc
            inx b
            inr h
            inr h
            inr h
            inr h
            mov a, c
            cpi FDD_DIRECTORY_SECTOR + 4
            jnz @directory

            xra a
            sta fdd_extent
@find_extent:
            lxi h, fdd_directory
            mvi b, 128
@entry:
            push b
            push h
            mov a, m
            ora a ; user 0 only
            jnz @skip
            lhld fdd_name
            xchg
            pop h
            push h
            inx h
            mvi b, 11
@name:
            mov a, m
            ani 0x7f ; extension attribute bits
            mov c, a
            ldax d
            cmp c
            jnz @skip
            inx h
            inx d
            dcr b
            jnz @name
            lda fdd_extent
            cmp m
            jz @found
@skip:
            pop h
            pop b
            lxi d, 32
            dad d
            dcr b
            jnz @entry
            stc
            ret
@found:
            pop h
            pop b
            lxi d, 15
            dad d
            mov a, m ; number of 128-byte records in this extent
            ora a
            jz @bad
            cpi 129
            jnc @bad
            sta fdd_records
            inx h
            shld fdd_cluster_ptr

@cluster:
            lhld fdd_cluster_ptr
            mov e, m
            inx h
            mov d, m
            inx h
            shld fdd_cluster_ptr
            xchg
            ; cluster 0 and 1 are the directory, valid data clusters 2..389.
            lxi d, -2
            dad d
            jnc @bad
            lxi d, -388
            dad d
            jc @bad
            lxi d, 390
            dad d
            dad h
            lxi d, FDD_DIRECTORY_SECTOR
            dad d
            shld fdd_sector
            call @data
            rc
            call @next_sector
            rz
            rc
            lhld fdd_sector
            inx h
            shld fdd_sector
            call @data
            rc
            call @next_sector
            rz
            rc
            jmp @cluster

; After a sector: Z if finished. Carry if short file. Otherwise continue
; within this extent, or restart the scan for the next extent.
@next_sector:
            lhld fdd_remaining
            mov a, h
            ora l
            rz
            lda fdd_records
            sui 8
            jc @bad
            sta fdd_records
            rnz
            pop h ; discard return to this extent's cluster loop
            lxi h, fdd_extent
            inr m
            jmp @find_extent

@data:
            lhld fdd_sector
            mov b, h
            mov c, l
            lxi h, fdd_buffer
            call fdc_read_sector
            rc
            ; Copy min(remaining, sector size, records * 128) bytes.
            lda fdd_records
            cpi 8
            mvi a, 8
            jnc @record_count
            lda fdd_records
@record_count:
            rrc
            mov d, a
            ani 0x80
            mov e, a
            mov a, d
            ani 0x7f
            mov d, a
            lhld fdd_remaining
            mov a, l
            sub e
            mov c, a
            mov a, h
            sbb d
            mov b, a
            jnc @length
            xchg
            lxi b, 0
@length:
            mov h, b
            mov l, c
            shld fdd_remaining
            mov b, d
            mov c, e
            lhld fdd_destination
            push h
            dad b
            shld fdd_destination
            pop d
            lxi h, fdd_buffer
            ; Stack copies can clobber the two bytes immediately below this
            ; sector on an IRQ. Those bytes belong to the preceding sector.
            lda fdd_mapping
            ora a
            jz @copy
            rrc
            rrc
            ani 3
            ori RAM_DISK_M_8F
@copy:
            CALL_RAM_DISK_FUNC_BANK(mem_copy)
            ret
@bad:
            stc
            ret

.pack
fdd_name:        .storage 2
fdd_destination: .storage 2
fdd_remaining:   .storage 2
fdd_cluster_ptr: .storage 2
fdd_sector:      .storage 2
fdd_mapping:     .storage 1
fdd_extent:      .storage 1
fdd_records:     .storage 1
fdd_directory:   .storage 4 * FDD_SECTOR_LEN
fdd_buffer:      .storage FDD_SECTOR_LEN
.endpack