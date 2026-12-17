# Exact-snapshot publisher for the independent RH850 S1 empty I2C templates.
param([switch]$DryRun,[switch]$Yes,[string]$RulesRoot='',
      [string]$Message='Update RH850 S1 empty I2C template')
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'first_publication_review.ps1')
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
$name=Split-Path -Leaf $root
$targetPath=Join-Path $PSScriptRoot 'github_target.json'
$target=[IO.File]::ReadAllText($targetPath)|ConvertFrom-Json
if($target.repository -cne ('released/'+$name) -or $target.visibility -cnotin @('PUBLIC','PRIVATE') -or $target.branch -cne 'main') {throw 'Invalid pinned publication target.'}
function RepoGit([string[]]$ArgsList) {
    foreach($variable in @('GIT_DIR','GIT_WORK_TREE','GIT_COMMON_DIR','GIT_INDEX_FILE','GIT_OBJECT_DIRECTORY','GIT_ALTERNATE_OBJECT_DIRECTORIES','GIT_NAMESPACE','GIT_CONFIG_PARAMETERS')) {
        if([Environment]::GetEnvironmentVariable($variable)){throw ('Git override refused: '+$variable)}
    }
    if($env:GIT_CONFIG_COUNT){
        if($env:GIT_CONFIG_COUNT -notmatch '^([0-9]|[1-5][0-9]|6[0-4])$'){throw 'Invalid inherited Git configuration.'}
        for($i=0;$i -lt [int]$env:GIT_CONFIG_COUNT;$i++) {if([Environment]::GetEnvironmentVariable('GIT_CONFIG_KEY_'+$i) -cne 'safe.directory'){throw 'Only inherited safe.directory is permitted.'}}
    }
    $literal=if($ArgsList[0] -ceq 'check-ignore'){'--no-literal-pathspecs'}else{'--literal-pathspecs'}
    $result=& git $literal -C $root @ArgsList
    if($LASTEXITCODE){throw "git $($ArgsList[0]) failed ($LASTEXITCODE)."}
    return $result
}
function Snapshot {
    $paths=@((RepoGit @('ls-files','--cached','--others','--exclude-standard')) | Sort-Object -Unique)
    foreach($path in $paths){
        $file=Join-Path $root $path
        if($path -notmatch '^[A-Za-z0-9_.+/-]+$' -or $path -match '(^|/)\.\.?(/|$)' -or
           $path -match '^(tmp|test_bins|trash|docs/internal|docs/development)(/|$)|(^|/)(AGENTS\.md|CLAUDE\.md|HANDOFF\.md|CODEX_HANDOFF\.md|SELF_CHECK\.md|WORKSPACE_RULES\.md|MANUAL_CLEANUP\.md|github_push\.bat|\.env[^/]*)$' -or
           ($path -like 'DefaultBuild/*') -or
           ($path -notmatch '(^\.(gitignore|gitattributes)$|\.(c|h|asm|inc|md|txt|ps1|bat|scfg|mtpj|json|html|pdf|properties|mjs)$)')){
            throw "Out of scope: $path"
        }
        $node=Get-Item -LiteralPath $file -Force
        for($ancestor=$node;$ancestor -and $ancestor.FullName -ine $root;
            $ancestor=$(if($ancestor -is [IO.DirectoryInfo]){$ancestor.Parent}else{$ancestor.Directory})){
            if($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Reparse input: $path"}
        }
        if(!$ancestor -or $node.PSIsContainer){throw "Not a project-owned file: $path"}
        if([IO.Path]::GetExtension($path) -cne '.pdf'){
            $text=[IO.File]::ReadAllText($file)
            if($text -match '(?i)[A-Z]:[\\/](SourceCode|Users|11101465)[\\/]|BEGIN [A-Z ]*PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}'){
                throw "Private path or protected content in $path"
            }
        }
        [ordered]@{path=$path;sha256=(Get-FileHash -LiteralPath $file).Hash}
    }
}
try {
    if($name -notmatch '^Sample_Project_RH850_S1_I2C_Empty_Boot(?:16|32|64)K(?:_app)?$'){throw 'Unsupported S1 empty project.'}
    if([string]::IsNullOrWhiteSpace($Message)){throw 'A commit message is required.'}
    $repository='released/'+$name
    $remote='https://github.com/'+$repository+'.git'
    if(((RepoGit @('rev-parse','--show-toplevel')) -ireplace '/','\') -ine $root -or
       (RepoGit @('symbolic-ref','--short','HEAD')) -cne 'main'){
        throw 'Expected this exact project root on main.'
    }
    foreach($argsList in @(@('remote','get-url','--all','origin'),@('remote','get-url','--push','--all','origin'))){
        $urls=@(RepoGit $argsList)
        if($urls.Count -ne 1 -or $urls[0] -cne $remote){throw 'Unexpected origin.'}
    }
    $identity=& gh repo view $repository --json nameWithOwner,visibility,defaultBranchRef,isArchived
    if($LASTEXITCODE){throw 'GitHub identity check failed.'}
    $identity=$identity|ConvertFrom-Json
    if($identity.nameWithOwner -cne $repository -or $identity.visibility -cne $target.visibility -or $identity.isArchived){
        throw 'Expected the active exact repository and pinned visibility.'
    }
    $refs=@(RepoGit @('ls-remote','origin'))
    $first=!$refs.Count
    $head=& git -C $root rev-parse -q --verify HEAD
    if($LASTEXITCODE -notin @(0,1)){throw 'Unable to determine local HEAD.'}
    if(!$first){
        if($identity.defaultBranchRef.name -cne 'main' -or
           (RepoGit @('rev-parse','--abbrev-ref','@{upstream}')) -cne 'origin/main' -or
           ($head+[char]9+'refs/heads/main') -cnotin $refs){throw 'Local main must match its upstream before this update.'}
    }
    foreach($marker in 'index.lock','MERGE_HEAD','REVERT_HEAD','CHERRY_PICK_HEAD','rebase-apply','rebase-merge'){
        if(Test-Path -LiteralPath (Join-Path $root (RepoGit @('rev-parse','--git-path',$marker)))){throw "Active Git operation: $marker"}
    }
    if(RepoGit @('diff','--cached','--name-only')){throw 'An existing staged change needs review.'}
    $rows=@(Snapshot)
    $scope=Get-FirstPublicationTextHash (ConvertTo-Json -InputObject $rows -Depth 5 -Compress)
    $firstHash=Get-FirstPublicationTextHash ($scope+';HEAD='+$head)
    $rulesHash=''
    if($first){
        if(!$RulesRoot){throw 'Supply the canonical RulesRoot for the first release audit.'}
        $rules=@((Get-FileHash -LiteralPath (Join-Path $root 'AGENTS.md')).Hash)
        foreach($file in 'AGENTS.md','rules/public-docs-publication.md','rules/mcu-device.md','rules/process-verification.md'){
            $rules+=(Get-FileHash -LiteralPath (Join-Path $RulesRoot $file)).Hash
        }
        $rulesHash=Get-FirstPublicationTextHash ($rules -join ':')
    }
    Write-Host "$repository / main / $($target.visibility) $($rows.Count) files"
    Write-Host "SCOPE $scope"
    Write-Host "FIRST REVIEW SNAPSHOT $firstHash RULES $rulesHash"
    if($DryRun){exit 0}
    foreach($private in 'docs/internal/PUBLICATION_APPROVAL.json','docs/internal/FIRST_PUBLISH_REVIEW.psd1'){
        if(RepoGit @('ls-files','--',$private)){throw "Review records must stay outside the index: $private"}
        [void](RepoGit @('check-ignore','--',$private))
    }
    $receiptPath=Join-Path $root 'docs/internal/PUBLICATION_APPROVAL.json'
    $receipt=[IO.File]::ReadAllText($receiptPath)|ConvertFrom-Json
    if($receipt.repository -cne $repository -or $receipt.scope_sha256 -cne $scope -or
       $receipt.visibility -cne $target.visibility -or !$receipt.evidence -or ($target.visibility -ceq 'PUBLIC' -and !$receipt.explicit_empty_template_exception)){throw 'This exact snapshot needs matching publication approval. No board validation is inferred.'}
    $seal=$null
    if($first){
        $review=@{Root=$root; Domain='mcu'; Repository=$repository; Visibility=$target.visibility.ToLowerInvariant(); Branch='main'
                  SnapshotSha256=$firstHash; RulesSha256=$rulesHash; FirmwareRelated=$true}
        $seal=Assert-FirstPublicationReview @review
    }
    if(!$Yes -and (Read-Host 'Type PUSH to commit and push the reviewed snapshot') -cne 'PUSH'){
        Write-Host 'Canceled without changes.'
        exit 0
    }
    $receiptHash=(Get-FileHash -LiteralPath $receiptPath).Hash
    function AssertUnchanged {
        if((Get-FirstPublicationTextHash (ConvertTo-Json -InputObject @(Snapshot) -Depth 5 -Compress)) -cne $scope -or
           (Get-FileHash -LiteralPath $receiptPath).Hash -cne $receiptHash){throw 'Reviewed files or evidence changed.'}
        if($seal){Assert-FirstPublicationSeal $seal}
    }
    AssertUnchanged
    $paths=@($rows.path)
    [void](RepoGit (@('add','--')+$paths))
    $staged=@(RepoGit @('diff','--cached','--name-only'))
    if($staged | Where-Object {$_ -cnotin $paths}){throw 'An unreviewed file is staged.'}
    foreach($path in $paths){
        $digest=RepoGit @('hash-object','--no-filters','--',$path)
        if((RepoGit @('rev-parse',(':'+$path))) -cne $digest){throw ('Staged file bytes changed: '+$path)}
    }
    $tree=RepoGit @('write-tree')
    AssertUnchanged
    if($staged.Count){[void](RepoGit @('commit','-m',$Message))}
    $commit=RepoGit @('rev-parse','HEAD')
    if((RepoGit @('rev-parse','HEAD^{tree}')) -cne $tree){throw 'Commit hook changed the approved tree.'}
    if($first -and $head -and !$staged.Count){throw 'Existing unpublished history needs explicit reconciliation.'}
    if($head -and $staged.Count -and (RepoGit @('rev-parse','HEAD^')) -cne $head){throw 'The reviewed commit had an unexpected parent.'}
    if(!$head -and @(RepoGit @('rev-list','HEAD')).Count -ne 1){throw 'Initial release has unexpected history.'}
    if(Compare-Object -CaseSensitive $paths @(RepoGit @('ls-tree','-r','--name-only','HEAD'))){throw 'Unexpected outgoing tree.'}
    AssertUnchanged
    if($seal){Assert-FirstPublicationHead $seal (RepoGit @('rev-parse','HEAD')) $commit}
    $currentRefs=@(RepoGit @('ls-remote','origin'))
    if(($refs -join [Environment]::NewLine) -cne ($currentRefs -join [Environment]::NewLine)){throw 'GitHub refs changed after review.'}
    [void](RepoGit @('push','--no-force','--no-follow-tags','--recurse-submodules=no','-u','origin',($commit+':refs/heads/main')))
    if((RepoGit @('ls-remote','origin','refs/heads/main')) -cne ($commit+[char]9+'refs/heads/main')){throw 'Remote main verification failed.'}
    if((RepoGit @('rev-parse','HEAD')) -cne $commit){throw 'Local HEAD changed after the verified push.'}
    [void](RepoGit @('branch','--set-upstream-to=origin/main','main'))
    if((RepoGit @('rev-parse','--abbrev-ref','@{upstream}')) -cne 'origin/main'){throw 'Upstream verification failed.'}
    Write-Host "VERIFIED $repository $commit"
    exit 0
}catch{
    Write-Error $_.Exception.Message -ErrorAction Continue
    exit 1
}
