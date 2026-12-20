	; This line is for proper formatting in VSCode

; char types
CHAR_TYPE_ENEMY	= 0b0000_0001
CHAR_TYPE_ALLY	= 0b0000_0010
CHAR_TYPE_ALL	= $FF


; Char runtime data struct.
.struct char(actor)
	next_ptr:	  word ; NULL if it's the last actor in the list
	impacted_ptr: word ; can be called by a hero, char, overlay, etc. to affect this char
	dir:		  byte ; movement direction
    id:			  byte
    type:    	  byte
	health:		  byte ; Remaining health points
.endstruct

.if char.size > $100
	.error "ERROR: char.size (", char.size, ") > $100"
.endif