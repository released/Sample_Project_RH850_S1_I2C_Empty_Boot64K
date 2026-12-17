param([switch]$Apply)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot)).TrimEnd('\')
$name=Split-Path -Leaf $root
if($name -notmatch '^Sample_Project_RH850_S1_I2C_Empty_Boot(?:16|32|64)K(?:_app)?$') {throw 'Unexpected project root.'}
$output=Join-Path $root 'DefaultBuild'
foreach($path in @($root,$output)) {
    if(!(Test-Path -LiteralPath $path)) {return}
    if((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked build directories are not clean targets.'}
}
$active=Get-CimInstance Win32_Process | Where-Object {$_.Name -in @('CubeSuite+.exe','ccrh.exe','asrh.exe','rlink.exe') -and $_.CommandLine -and $_.CommandLine.Contains($root)}
if($active) {throw 'A matching build/IDE process is active; preserve outputs.'}
[xml]$project=[IO.File]::ReadAllText((Join-Path $root ($name+'.mtpj')))
$allow=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach($n in $project.SelectNodes('//Instance[Type="File"]/RelativePath')) {
    $rel=$n.InnerText
    if([IO.Path]::GetExtension($rel) -notin @('.c','.asm')) {continue}
    $stem=[IO.Path]::GetFileNameWithoutExtension($rel)
    [void]$allow.Add($stem+'.obj')
    if($rel.EndsWith('.c')) {
        foreach($suffix in @('.asm','.frt.ud','.drv.ud')) {[void]$allow.Add($stem+$suffix)}
    } else {[void]$allow.Add($stem+'.asm.ud')}
}
foreach($suffix in @('.clnk','.clnk.ud','.lk.ud','.udm')) {[void]$allow.Add($name+$suffix)}
$selected=@(Get-ChildItem -LiteralPath $output -File -Force | Where-Object {$allow.Contains($_.Name)})
$kept=@(Get-ChildItem -LiteralPath $output -File -Force | Where-Object {!$allow.Contains($_.Name)} | ForEach-Object {@{Path=$_.FullName;Hash=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash}})
[long]$bytes=0
foreach($file in $selected) {
    $full=[IO.Path]::GetFullPath($file.FullName)
    if(!$full.StartsWith($output+'\',[StringComparison]::OrdinalIgnoreCase) -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Unsafe clean target.'}
    $bytes+=$file.Length
}
if($Apply) {
    foreach($file in $selected) {Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop}
    foreach($file in $kept) {if((Get-FileHash -LiteralPath $file.Path -Algorithm SHA256).Hash -cne $file.Hash) {throw 'A protected output changed.'}}
    [IO.File]::WriteAllText((Join-Path $root 'docs/internal/clean_result.json'),(@{RemovedFiles=$selected.Count;RemovedBytes=$bytes;PreservedFiles=$kept.Count;PreservedHashes=$kept}|ConvertTo-Json -Depth 5))
}
Write-Host ($name+': '+$(if($Apply){'removed'}else{'preview'})+' '+$selected.Count+' compiler intermediates / '+$bytes+' bytes; retained images, symbols, map and unknown files.')
