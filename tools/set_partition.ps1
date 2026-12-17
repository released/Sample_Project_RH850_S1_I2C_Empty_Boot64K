param([ValidateSet(16,32,64,128)][int]$BootKiB=64)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$name=Split-Path -Leaf $root
$app=$name.EndsWith('_app')
$boot=[uint32]($BootKiB*1024)
$utf8=New-Object Text.UTF8Encoding($false)
$h=Join-Path $root 'boot_layout.h'
$text=[IO.File]::ReadAllText($h)
$text=[regex]::Replace($text,'(?m)^#define BOOT_FLASH_SIZE\s+\([^\r\n]+\)',('#define BOOT_FLASH_SIZE             (0x{0:X8}UL)' -f $boot))
[IO.File]::WriteAllText($h,$text,$utf8)
$path=Join-Path $root ($name+'.mtpj')
[xml]$x=[IO.File]::ReadAllText($path)
$start=if($app){'APP_ENTRY/{0:X8},RESET/{1:X8},EIINTTBL.const/{2:X8},.const,.INIT_DSEC.const,.INIT_BSEC.const,.text,.data,RAM_READ.text/{3:X8}' -f $boot,($boot+0x200),($boot+0x400),($boot+0x1000)}else{'RESET/00000000,EIINTTBL.const/00000200,.const,.INIT_DSEC.const,.INIT_BSEC.const,.text,.data,RAM_READ.text,R_FCL_CODE_ROM.text,R_FCL_CONST.const,R_FCL_CODE_USRINT.text,R_FCL_CODE_USR.text,R_FCL_CODE_RAM.text,R_FCL_CODE_ROMRAM.text,R_FCL_CODE_RAM_EX_PROT.text/00000600'}
$start+=if($app){',.data.R,.bss,.stack.bss/FEDF0000,READ_RAM.bss/FEDF7000'}else{',.data.R,.bss,R_FCL_DATA.bss,.stack.bss/FEDF0000,READ_RAM.bss/FEDF7000,FCL_RESERVED.bss/FEDF8000'}
$x.SelectSingleNode('//LinkOptionStart-0').InnerText=$start
$x.Save($path)
Write-Host ('Updated this project only: Boot='+$BootKiB+'KiB. Update/rebuild the paired project separately. Post-build enforces fit.')
