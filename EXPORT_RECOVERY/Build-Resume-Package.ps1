$ErrorActionPreference = 'Stop'
$destination = 'C:\Users\BicajanM\Downloads\RETETE'
$recovery = $PSScriptRoot
$package = Join-Path $recovery 'RETETE_TEXT_RESUME_20261204'
$transcripts = Join-Path $package 'transcripts'
$null = New-Item -ItemType Directory -Path $transcripts -Force
$utf8 = New-Object Text.UTF8Encoding($false)
$old = Get-Content -LiteralPath (Join-Path $recovery 'EXPORT_STATUS.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$livePath = Join-Path $destination 'LIVE_INVENTORY_20261204.json'
$live = Get-Content -LiteralPath $livePath -Raw -Encoding UTF8 | ConvertFrom-Json
$files = @(Get-ChildItem -LiteralPath $destination -File)
$verified = @(54,55,56)
$lastMessages = @{
    54 = 'untul pus peste cartofi sau cate un cub mic in 2-3 locuri din vas.'
    55 = 'si fierbere lenta lunga, nu multa faina.'
    56 = 'toast'
}
$firstMessages = @{
    54 = 'Am in total 400 - 500 gr ceafa si piept porc si un vas de iena, ceva sa bag la cuptor acuma aprox ora 23 si sa il scot dimineata pe la 6'
    55 = 'Cauta top 5 cele mai bune retete de ciorba marocana de vita si sa facem una si mai buna'
    56 = 'Sos chimiciuri'
}
$expectedMessages = @{54=10;55=2;56=2}
$entries = [System.Collections.Generic.List[object]]::new()
$sourceConversations = @($old.conversations)
$new = @($live.inventory | Where-Object { $_.url -notin @($old.conversations.url) })
if ($new.Count -ne 1 -or -not $new[0].label.StartsWith('Resume transcript export')) { throw 'Unexpected inventory difference; inspect live inventory.' }
$sourceConversations += [pscustomobject]@{number=136;title='Resume transcript export';url=$new[0].url}
foreach ($c in $sourceConversations) {
    $number = [int]$c.number
    $prefix = '{0:D3}_' -f $number
    $textFiles = @($files | Where-Object { $_.Name.StartsWith($prefix) -and $_.Extension -in @('.txt','.md') })
    $htmlFiles = @($files | Where-Object { $_.Name.StartsWith($prefix) -and $_.Extension -in @('.html','.htm') })
    if ($textFiles.Count -gt 1) { throw "Ambiguous transcript number $number" }
    $textFile = $null
    $status = 'NOT_EXPORTED'
    $messageCount = $null
    $sha256 = $null
    $bytes = 0
    $firstLastVerified = $false
    $notes = 'Live history and attachments not yet verified.'
    if ($textFiles.Count -eq 1) {
        $textFile = $textFiles[0]
        if ($textFile.Length -eq 0) { throw "Empty transcript: $($textFile.Name)" }
        $body = [IO.File]::ReadAllText($textFile.FullName, [Text.Encoding]::UTF8)
        $sha256 = (Get-FileHash -LiteralPath $textFile.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        $bytes = $textFile.Length
        $status = 'TEXT_PRESENT_FULL_HISTORY_UNVERIFIED'
        if ($number -in $verified) {
            $messageCount = [regex]::Matches($body, '(?m)^===== (User|Assistant)').Count
            if ($messageCount -ne $expectedMessages[$number]) { throw "Wrong message count: $number" }
            if (-not $body.Contains($firstMessages[$number])) { throw "First message absent: $number" }
            if (-not $body.TrimEnd().EndsWith($lastMessages[$number])) { throw "Last message absent: $number" }
            if ($body.Contains([char]0xfffd)) { throw "UTF-8 replacement character in new transcript: $number" }
            $status = 'VERIFIED_AVAILABLE_HISTORY'
            $firstLastVerified = $true
            $notes = 'Native message Copy controls; text pasted into Notepad++; first/last and intervening live history checked; disk existence, non-empty UTF-8 content and last message verified. No attachment binaries observed.'
        }
        if ($number -eq 53) {
            if ($sha256 -ne 'b52c052fa75c78e505669e2cf206aba195bd53d4a04f6fb1f0189b64e67eaf0e') { throw 'Recovered 053 differs from its source.' }
            $notes = 'Recovered Markdown copied unchanged to destination; SHA-256 matches recovery source. Available live history still requires verification. Attachment binaries not included.'
        }
        Copy-Item -LiteralPath $textFile.FullName -Destination (Join-Path $transcripts $textFile.Name) -Force
        if ((Get-FileHash -LiteralPath (Join-Path $transcripts $textFile.Name)).Hash.ToLowerInvariant() -ne $sha256) { throw "Package copy differs: $number" }
    } elseif ($htmlFiles.Count) {
        $status = 'HTML_ONLY_TEXT_EXPORT_PENDING'
        $notes = 'Original HTML retained untouched in destination; not included in text ZIP. Plain-text conversion and live history verification remain pending.'
    }
    $inLive = $c.url -in @($live.inventory.url)
    if (-not $inLive) { $notes += ' Not present in the current live project list; open preserved source URL directly before deciding availability.' }
    $entries.Add([pscustomobject][ordered]@{
        number=$number;title=$c.title;url=$c.url;in_live_inventory=$inLive
        status=$status;full_history_verified=($number -in $verified);first_and_last_verified=$firstLastVerified
        file=$(if ($textFile) { $textFile.Name } else { $null })
        original_local_path=$(if ($textFile) { $textFile.FullName } else { $null })
        archive_path=$(if ($textFile) { 'transcripts/'+$textFile.Name } else { $null })
        bytes=$bytes;sha256=$sha256;message_count=$messageCount
        html_source_files=@($htmlFiles.Name);notes=$notes
    })
}
$errorText = 'Computer Use has been stopped for this turn because it could not determine the current browser URL on Windows with enough confidence to enforce policy. Stop your work and send a final message noting why Computer Use ended.'
$next = $entries | Where-Object number -eq 57
$counts = [ordered]@{
    previous_inventory=135;live_inventory=$live.inventory.Count;combined_inventory=$entries.Count
    plain_text_transcripts=@($entries | Where-Object file).Count
    full_history_verified_this_resume=@($entries | Where-Object full_history_verified).Count
    existing_text_requiring_live_verification=@($entries | Where-Object {$_.file -and -not $_.full_history_verified}).Count
    html_only=@($entries | Where-Object status -eq 'HTML_ONLY_TEXT_EXPORT_PENDING').Count
    not_exported=@($entries | Where-Object status -eq 'NOT_EXPORTED').Count
}
$checkpoint = [ordered]@{
    checkpoint_date='2026-12-04';recorded_at_utc=[DateTimeOffset]::UtcNow.ToString('o')
    destination=$destination;overall_status='PARTIAL_STOPPED_BY_COMPUTER_USE_SECURITY'
    exact_observed_error=$errorText;counts=$counts
    next_number=$next.number;next_title=$next.title;next_url=$next.url
    completed_verified_numbers=$verified
    recovered_unchanged_number=53
    not_exported_numbers=@($entries | Where-Object status -eq 'NOT_EXPORTED' | ForEach-Object number)
    text_conversion_pending_numbers=@($entries | Where-Object status -eq 'HTML_ONLY_TEXT_EXPORT_PENDING' | ForEach-Object number)
    pending_full_history_verification=@($entries | Where-Object {-not $_.full_history_verified} | ForEach-Object number)
    conversations=$entries
}
[IO.File]::WriteAllText((Join-Path $package 'EXPORT_CHECKPOINT.json'), ($checkpoint | ConvertTo-Json -Depth 10), $utf8)
Copy-Item -LiteralPath $livePath -Destination (Join-Path $package 'LIVE_INVENTORY_20261204.json') -Force
Copy-Item -LiteralPath (Join-Path $destination '054_VERIFICATION.json') -Destination (Join-Path $package '054_CAPTURE_LOG.json') -Force
$index = [System.Collections.Generic.List[string]]::new()
$index.Add('# Retete — partial text export, 2026-12-04')
$index.Add('')
$index.Add('50 plain-text transcripts included. Only 054–056 were checked against available live history during this resume. Other existing transcripts remain unverified; file presence does not establish completeness.')
$index.Add('')
$index.Add('Live list: 135 conversations. Preserved combined inventory: 136. New entry 136 is Resume transcript export. Existing 002 is absent from the live project list and remains pending direct-URL verification. Existing numbering is unchanged.')
$index.Add('')
$index.Add('| No. | Conversation / source | Actual text file | Verification status |')
$index.Add('|---:|---|---|---|')
foreach ($e in $entries) {
    $title = $e.title.Replace('|','\|')
    $link = '—'
    if ($e.file) { $link = '['+$e.file+'](transcripts/'+$e.file+')' }
    $index.Add('| '+('{0:D3}' -f $e.number)+' | ['+$title+']('+$e.url+') | '+$link+' | '+$e.status+' |')
}
$index.Add('')
$index.Add('See VERIFICATION_REPORT.txt and EXPORT_CHECKPOINT.json for pending work, hashes, original disk paths, attachment limitations and the exact blocking error.')
[IO.File]::WriteAllText((Join-Path $package 'INDEX.md'), [string]::Join("`r`n",$index), $utf8)
$report = @(
    'RETETE TEXT EXPORT — PARTIAL VERIFICATION REPORT',
    'Date: 2026-12-04',
    'Requested destination: '+$destination,
    'Live project inventory: 135 unique conversation URLs; list expanded and scrolled to its oldest entry, with additional end checks; pinned conversation included.',
    'Combined preserved inventory: 136. Original numbering 001–135 retained; newly discovered Resume transcript export appended as 136.',
    '002 Download Project Chats is absent from the current live project list; its preserved URL has not yet been read in this resume.',
    'Initial destination: HTML-only 003–006; Markdown 007–052. Existing files were not considered complete merely because present.',
    '053 recovered Markdown copied unchanged using File Explorer. Source/destination SHA-256: b52c052fa75c78e505669e2cf206aba195bd53d4a04f6fb1f0189b64e67eaf0e.',
    '054: 10 messages; first and last available messages and ordered intervening messages checked live. Raw message copies reordered by captured sequence without rewriting message wording.',
    '055: 2 messages; first/last and overlapping portions of the single long assistant response checked live; copied text includes its original links.',
    '056: 2 messages; first/last available messages checked live; entire native message copies saved.',
    '054–056: saved as UTF-8 text through Notepad++; disk files checked non-empty, message separator counts checked, and last captured messages found at file end.',
    '50 numbered plain-text transcripts packaged: 007–056. Existing 47 Markdown files require further live completeness verification.',
    '4 conversations have HTML only (003–006); these require plain-text exports and live completeness checks. Original HTML and asset directories remain untouched and are excluded from this ZIP.',
    '82 inventory entries have no plain-text transcript yet (001, 002, 057–136).',
    'Attachment binaries were not exported. For 007–053, attachment and unreadable-message coverage is inherited from existing files and remains unverified. No attachment binaries were observed in 054–056.',
    'No chats, submitted messages or sharing settings were changed.',
    'No complete-coverage claim is made. Readable prior history, older lazy-loaded messages and attachments remain unchecked for all entries except 054–056.',
    'Next conversation: 057 — '+$next.title,
    'Next URL: '+$next.url,
    'Stopping reason: computer-control tool stopped the turn on browser URL confidence/security grounds.',
    'Exact observed error: '+$errorText,
    'The updated index, report, checkpoint and ZIP were created locally in the project recovery folder after computer control stopped. They have not been copied to Downloads\RETETE because UI control was unavailable.'
)
[IO.File]::WriteAllText((Join-Path $package 'VERIFICATION_REPORT.txt'), [string]::Join("`r`n",$report), $utf8)
$zip = Join-Path $recovery 'RETETE_TEXT_PARTIAL_050_of_136_20261204.zip'
Compress-Archive -Path (Join-Path $package '*') -DestinationPath $zip -Force
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    $actual = @($archive.Entries | Where-Object {$_.FullName -match '^transcripts[/\\].+\.(txt|md)$'})
    if ($actual.Count -ne 50) { throw "ZIP transcript count: $($actual.Count)" }
    if (@($archive.Entries | Where-Object {$_.FullName -match '\.(html|htm)$'}).Count) { throw 'Unexpected HTML in ZIP' }
} finally { $archive.Dispose() }
[pscustomobject]@{counts=$counts;zip=$zip;zip_bytes=(Get-Item -LiteralPath $zip).Length;checkpoint=(Join-Path $package 'EXPORT_CHECKPOINT.json');index=(Join-Path $package 'INDEX.md');report=(Join-Path $package 'VERIFICATION_REPORT.txt')} | ConvertTo-Json -Depth 4
