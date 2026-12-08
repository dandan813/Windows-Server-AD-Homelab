# Get-ADHealthReport.ps1 - builds an HTML health report of the domain (run on the domain controller)
$domain = Get-ADDomain
$forest = Get-ADForest
$out    = "C:\Scripts\AD-Health-Report-$(Get-Date -Format 'yyyy-MM-dd').html"

$users    = @(Get-ADUser -Filter * -Properties PasswordNeverExpires)
$locked   = @(Search-ADAccount -LockedOut -UsersOnly | Select-Object Name, SamAccountName)
$disabled = @($users | Where-Object { -not $_.Enabled } | Select-Object Name, SamAccountName)
$dcs      = Get-ADDomainController -Filter * | Select-Object Name, IPv4Address, OperatingSystem, IsGlobalCatalog

$summary = [pscustomobject]@{
    'Domain'                 = $domain.DNSRoot
    'Domain controllers'     = @($dcs).Count
    'Total users'            = $users.Count
    'Enabled users'          = @($users | Where-Object Enabled).Count
    'Disabled users'         = $disabled.Count
    'Locked out users'       = $locked.Count
    'Computers'              = @(Get-ADComputer -Filter *).Count
}
$fsmo = [pscustomobject]@{
    'Schema Master'         = $forest.SchemaMaster
    'Domain Naming Master'  = $forest.DomainNamingMaster
    'PDC Emulator'          = $domain.PDCEmulator
    'RID Master'            = $domain.RIDMaster
    'Infrastructure Master' = $domain.InfrastructureMaster
}
$groups = Get-ADGroup -Filter "Name -like 'gg_*'" | Sort-Object Name | ForEach-Object {
    [pscustomobject]@{ Group = $_.Name; Members = @(Get-ADGroupMember $_ -Recursive).Count }
}
$dcdiag = (dcdiag /q 2>&1 | Out-String).Trim()
if (-not $dcdiag) { $dcdiag = 'All dcdiag tests passed.' }

function Section($Title, $Data, [switch]$List) {
    if (-not $Data -or @($Data).Count -eq 0) { return "<h2>$Title</h2><p class='ok'>None</p>" }
    $as = if ($List) { 'List' } else { 'Table' }
    ($Data | ConvertTo-Html -As $as -Fragment -PreContent "<h2>$Title</h2>") -join "`n"
}

$css = '<style>body{font-family:Segoe UI,Arial;margin:32px;color:#1f2933}h1,h2{color:#0b3d91}
h2{border-bottom:2px solid #d9e2ec;padding-bottom:4px;margin-top:28px}table{border-collapse:collapse}
th,td{border:1px solid #d9e2ec;padding:6px 12px;text-align:left}th{background:#f0f4f8}
pre{background:#f0f4f8;padding:12px}.ok{color:#127a3a}</style>'

$body = @(
    "<h1>Active Directory Health Report</h1><p>$($domain.DNSRoot) - generated $(Get-Date -Format 'yyyy-MM-dd HH:mm') by $env:USERNAME</p>"
    (Section 'Summary' $summary -List)
    (Section 'Domain Controllers' $dcs)
    (Section 'FSMO Roles' $fsmo -List)
    (Section 'Locked Out Users' $locked)
    (Section 'Disabled Users' $disabled)
    (Section 'Department Group Membership' $groups)
    "<h2>dcdiag /q</h2><pre>$([System.Net.WebUtility]::HtmlEncode($dcdiag))</pre>"
) -join "`n"

ConvertTo-Html -Head $css -Body $body -Title 'AD Health Report' | Out-File $out -Encoding utf8
Write-Host "Report saved: $out" -ForegroundColor Green
Invoke-Item $out
