$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$name=Split-Path -Leaf $root
$app=$name.EndsWith('_app')
$h=[IO.File]::ReadAllText((Join-Path $root 'boot_layout.h'))
$boot=[Convert]::ToUInt32(([regex]::Match($h,'#define BOOT_FLASH_SIZE\s+\(0x([0-9A-Fa-f]+)UL\)')).Groups[1].Value,16)
$dir=Join-Path $root 'DefaultBuild'
$hex=Join-Path $dir ($name+'.mot')
if(!(Test-Path -LiteralPath $hex)) {throw ('Missing current link S-record: '+$hex)}
$bytes=New-Object 'Collections.Generic.Dictionary[uint32,byte]'
$eof=$false
foreach($line in [IO.File]::ReadAllLines($hex)) {
    if($line -notmatch '^S[0-9][0-9A-Fa-f]+$' -or ($line.Length%2) -ne 0) {throw 'Invalid S-record syntax.'}
    $r=New-Object byte[] (($line.Length-2)/2)
    for($i=0;$i -lt $r.Length;$i++) {$r[$i]=[Convert]::ToByte($line.Substring(2+$i*2,2),16)}
    $sum=0; foreach($b in $r) {$sum+=$b}
    if(($sum -band 255) -ne 255 -or $r.Length -ne $r[0]+1 -or $eof) {throw 'Invalid S-record checksum/length/order.'}
    $kind=[int]::Parse($line.Substring(1,1))
    if($kind -in @(1,2,3)) {
        $alen=$kind+1;[uint32]$at=0
        for($i=0;$i -lt $alen;$i++) {$at=$at*256+$r[1+$i]}
        for($i=1+$alen;$i -lt $r.Length-1;$i++) {if($bytes.ContainsKey($at)) {throw 'Overlapping S-record data.'};$bytes.Add($at,$r[$i]);$at++}
    } elseif($kind -in @(7,8,9)) {$eof=$true} elseif($kind -notin @(0,5,6)) {throw 'Unsupported S-record type.'}
}
if(!$eof -or !$bytes.Count) {throw 'Incomplete or empty HEX.'}
$addresses=@($bytes.Keys|Sort-Object)
[uint32]$first=$addresses[0]
[uint32]$last=$addresses[-1]
$start=if($app){$boot}else{0}
$limit=if($app){0x100000}else{$boot}
if($first -ne $start -or $last -ge $limit) {throw ('ROM crosses selected partition: first=0x{0:X8}, last=0x{1:X8}, limit=0x{2:X8}' -f $first,$last,$limit)}
$bootChecks=$null
if(!$app) {
    . (Join-Path $PSScriptRoot 'verify_boot_image.ps1')
    $bootChecks=Assert-S1BootImage $root $bytes $limit
}
if($app) {
    if($last -lt $boot+0x1000) {throw 'App code is missing.'}
    [uint32]$size=[Math]::Ceiling(($last-$boot+1)/256.0)*256
    $image=New-Object byte[] $size
    for($i=0;$i -lt $image.Length;$i++) {$image[$i]=255}
    foreach($pair in $bytes.GetEnumerator()) {$image[$pair.Key-$boot]=$pair.Value}
    if($image[0] -ne 0xE0 -or $image[1] -ne 2) {throw 'App entry must be the retained JR32 startup adapter.'}
    $delta=[BitConverter]::ToUInt32($image,2)
    if($delta -lt 0x1000 -or $delta -ge $size -or ($delta -band 1)) {throw 'App JR32 target is outside its code region.'}
    for($i=0;$i -lt 512;$i++) {
        $handler=[BitConverter]::ToUInt32($image,0x400+$i*4)
        if($handler -lt $boot+0x1000 -or $handler -ge $boot+$size -or ($handler -band 1)) {throw ('Invalid App IRQ table entry '+$i)}
    }
    [IO.File]::WriteAllBytes((Join-Path $dir ($name+'_update.bin')),$image)
    $lines=New-Object 'Collections.Generic.List[string]'
    $oldUpper=-1
    for($off=0;$off -lt $size;$off+=16) {
        $addr=$boot+$off; $hi=$addr -shr 16
        if($hi -ne $oldUpper) {$sum=6+($hi -shr 8)+($hi -band 255);$lines.Add((':02000004{0:X4}{1:X2}' -f $hi,((256-($sum -band 255)) -band 255)));$oldUpper=$hi}
        $low=$addr -band 65535;$sum=16+($low -shr 8)+($low -band 255);$line=':10{0:X4}00' -f $low
        for($i=0;$i -lt 16;$i++) {$b=$image[$off+$i];$line+=$b.ToString('X2');$sum+=$b}
        $lines.Add($line+(((256-($sum -band 255)) -band 255).ToString('X2')))
    }
    $lines.Add(':00000001FF')
    [IO.File]::WriteAllLines((Join-Path $dir ($name+'_program.hex')),$lines,[Text.Encoding]::ASCII)
} else {
    [IO.File]::Copy($hex,(Join-Path $dir ($name+'_program.mot')),$true)
}
$summary=[ordered]@{Device='R7F701684';Role=$(if($app){'App'}else{'Boot'});BootReservedBytes=$boot;LinkedFirst=$first;LinkedLast=$last;LinkedAddressSpan=($last-$first+1);LinkedDataBytes=$bytes.Count;HardwareValidated=$false}
$summary.Protocol='empty'
$summary.Validation='user_defined'
if($bootChecks) {foreach($item in $bootChecks.GetEnumerator()) {$summary[$item.Key]=$item.Value}}
if($app) {$summary.ImageBytes=$size}
[IO.File]::WriteAllText((Join-Path $dir 'image_summary.json'),($summary|ConvertTo-Json),(New-Object Text.UTF8Encoding($false)))
Write-Host ('PASS '+$summary.Role+' image boundary; occupied span='+$summary.LinkedAddressSpan+' bytes; reserved Boot='+($boot/1024)+'KiB. Hardware NOT RUN.')
