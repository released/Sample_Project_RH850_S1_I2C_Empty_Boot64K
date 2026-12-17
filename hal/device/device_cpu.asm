	.section ".text", text
	.align 4
	.public _Device_IrqSave
_Device_IrqSave:
	stsr 5,r10,0
	di
	jmp [lp]
	.public _Device_IrqRestore
_Device_IrqRestore:
	andi 0x20,r6,r10
	bnz .L.irq_kept_disabled
	ei
.L.irq_kept_disabled:
	jmp [lp]
	.public _Device_InstructionSync
_Device_InstructionSync:
	synci
	jmp [lp]
	.public _Device_ReadRomStart
_Device_ReadRomStart:
	mov #__sRAM_READ.text,r10
	jmp [lp]
	.public _Device_ReadRomSize
_Device_ReadRomSize:
	mov #__eRAM_READ.text,r10
	mov #__sRAM_READ.text,r11
	sub r11,r10
	jmp [lp]
