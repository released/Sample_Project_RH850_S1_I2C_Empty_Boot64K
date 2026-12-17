# Validate compiled Boot roots before publishing its programmer image.
function Assert-S1BootImage([string]$ProjectRoot,$Bytes,[uint32]$Limit) {
    $name=Split-Path -Leaf $ProjectRoot
    $contract=Get-Content -LiteralPath (Join-Path $ProjectRoot 'tools/boot_link_contract.json') -Raw -Encoding UTF8|ConvertFrom-Json
    $map=[IO.File]::ReadAllText((Join-Path $ProjectRoot ('DefaultBuild/'+$name+'.map')))
    $mapping=[regex]::Match($map,'(?s)\*\*\* Mapping List \*\*\*(.*?)\*\*\* Total Section Size \*\*\*')
    if(!$mapping.Success) {throw 'Boot map section list is missing.'}
    $sections=@{}
    foreach($m in [regex]::Matches($mapping.Groups[1].Value,'(?m)^([^ \r\n][^\r\n]*)\r?\n\s+([0-9a-fA-F]{8})\s+([0-9a-fA-F]{8})\s+([0-9a-fA-F]+)')) {
        $sections[$m.Groups[1].Value]=@{Start=[Convert]::ToUInt32($m.Groups[2].Value,16);End=[Convert]::ToUInt32($m.Groups[3].Value,16);Size=[Convert]::ToUInt32($m.Groups[4].Value,16)}
    }
    function Section([string]$Name) {
        if(!$sections.ContainsKey($Name)) {throw ('Required Boot section is missing: '+$Name)}
        return $sections[$Name]
    }
    $symbols=@{}
    foreach($symbol in @($contract.symbols)+@('_Device_UnhandledIsr','_Device_TimerIsr')) {
        $match=[regex]::Match($map,'(?m)^\s{2}'+[regex]::Escape($symbol)+'\s*\r?\n\s+([0-9a-fA-F]{8})\s+')
        if(!$match.Success) {throw ('Required Boot API is missing: '+$symbol)}
        $address=[Convert]::ToUInt32($match.Groups[1].Value,16)
        if($address -ge $Limit -or ($address -band 1)) {throw ('Boot API address is invalid: '+$symbol)}
        $symbols[$symbol]=$address
    }
    $reset=Section 'RESET';$vectors=Section 'EIINTTBL.const';$init=Section '.INIT_DSEC.const'
    if($reset.Start -ne 0 -or $reset.Size -gt 0x200 -or $symbols['__reset_vector'] -ne 0 -or
       $vectors.Start -ne 0x200 -or $vectors.Size -ne ($contract.vector_entries*4) -or $symbols['_INT_Vectors'] -ne 0x200 -or
       $init.Start -ne $contract.code_origin) {throw 'Boot Reset/vector/code layout changed.'}
    function Read-U32([uint32]$Address) {
        $data=New-Object byte[] 4
        for($i=0;$i -lt 4;$i++) {
            if(!$Bytes.ContainsKey([uint32]($Address+$i))) {throw 'Boot pointer bytes are missing.'}
            $data[$i]=$Bytes[[uint32]($Address+$i)]
        }
        return [BitConverter]::ToUInt32($data,0)
    }
    if(!$Bytes.ContainsKey([uint32]0) -or !$Bytes.ContainsKey([uint32]1) -or
       $Bytes[[uint32]0] -ne 0xE0 -or $Bytes[[uint32]1] -ne 2 -or (Read-U32 2) -ne $symbols['__start']) {throw 'Boot Reset JR32 target changed.'}
    foreach($binding in $contract.irq.PSObject.Properties){if([int]$binding.Name -ge $contract.vector_entries){throw 'Boot IRQ mapping exceeds selected table.'}}
    for($i=0;$i -lt $contract.vector_entries;$i++) {
        $binding=$contract.irq.PSObject.Properties[[string]$i]
        $expected=if($binding){$symbols[$binding.Value]}else{$symbols['_Device_UnhandledIsr']}
        if((Read-U32 ([uint32](0x200+4*$i))) -ne $expected) {throw ('Compiled Boot IRQ pointer changed: '+$i)}
    }
    $reader=Section 'RAM_READ.text';$readRam=Section 'READ_RAM.bss';$fclRam=Section 'FCL_RESERVED.bss'
    if(!$reader.Size -or $reader.End -ge $Limit -or $reader.Size -gt $readRam.Size -or
       $symbols['_Device_ReadRawRam'] -ne $reader.Start -or $readRam.Start -ne ([Convert]::ToUInt32('FEDF7000',16)) -or $readRam.Size -ne 0x1000 -or
       $fclRam.Start -ne ([Convert]::ToUInt32('FEDF8000',16)) -or $fclRam.Size -ne 0x7000) {throw 'Boot RAM execution contract changed.'}
    $order=@('R_FCL_CODE_USRINT.text','R_FCL_CODE_USR.text','R_FCL_CODE_RAM.text','R_FCL_CODE_ROMRAM.text','R_FCL_CODE_RAM_EX_PROT.text')
    [uint32]$previous=0
    foreach($section in $order) {
        $range=Section $section
        if($range.Start -lt $previous -or $range.End -ge $Limit -or ($range.Start -band 3)) {throw 'Boot FCL copy order/range changed.'}
        $previous=$range.Start
    }
    $first=Section $order[0];$last=Section $order[-1]
    if($last.End-$first.Start+1 -gt $fclRam.Size) {throw 'Boot FCL copy exceeds its RAM reservation.'}
    Write-Host ('PASS Boot compiled roots: '+$contract.symbols.Count+' symbols, Reset0,'+$contract.vector_entries+' IRQ pointers and bounded RAM/FCL copies.')
    return [ordered]@{BootCodeOrigin=$init.Start;RetainedSymbols=$contract.symbols.Count;VectorEntries=$contract.vector_entries;RamReaderBytes=$reader.Size;FclCopyRomSpan=($last.End-$first.Start+1)}
}
