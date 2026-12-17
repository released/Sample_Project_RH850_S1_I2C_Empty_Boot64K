	.section ".text", text
	.align 4
	.public _Device_JumpAsm
_Device_JumpAsm:
	di
    mov 0x00010400,r10
	ldsr r10,4,1
    mov 0x00010200,r10
	ldsr r10,3,1
	stsr 5,r10,0
	mov 0x8020,r11
	or r11,r10
	ldsr r10,5,0
	synci
    mov 0x00010000,r10
	jmp [r10]
