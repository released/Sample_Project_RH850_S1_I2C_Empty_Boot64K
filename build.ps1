$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$name=Split-Path -Leaf $root
$ide='C:/Program Files (x86)/Renesas Electronics/CS+/CC/CubeSuite+.exe'
if(!(Test-Path -LiteralPath $ide)) {throw 'Installed CS+ for CC is required.'}
[IO.Directory]::CreateDirectory((Join-Path $root 'docs/internal'))|Out-Null
$log=Join-Path $root 'docs/internal/build.log'
$p=Start-Process -FilePath $ide -ArgumentList ('/br "'+$root+'/'+$name+'.mtpj"') -RedirectStandardOutput $log -RedirectStandardError ($log+'.stderr') -WindowStyle Hidden -Wait -PassThru
$text=[IO.File]::ReadAllText($log)
$text -split '\r?\n' | Select-Object -Last 14 | Write-Host
if($text -notmatch 'Build ended\(Error:0, Warning:\d+\)' -or $text -match 'Failed:[1-9]') {throw ('CS+ rebuild failed: '+$log)}
