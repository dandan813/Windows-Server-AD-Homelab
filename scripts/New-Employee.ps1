# New-Employee.ps1 - onboards a new hire in one command (run on the domain controller)
# Example: .\New-Employee.ps1 -FirstName Maya -LastName Patel -Department Finance -Title "Staff Accountant" -Manager r.kim
param(
    [Parameter(Mandatory)][string]$FirstName,
    [Parameter(Mandatory)][string]$LastName,
    [Parameter(Mandatory)][ValidateSet('HR','Finance','Sales','IT','Management')][string]$Department,
    [Parameter(Mandatory)][string]$Title,
    [string]$Manager
)
$ErrorActionPreference = 'Stop'
$domain = Get-ADDomain
$dn     = $domain.DistinguishedName

# 1. Unique username: first initial + last name (m.patel, then m.patel2 if taken)
$base = ($FirstName.Substring(0,1) + '.' + $LastName).ToLower() -replace '[^a-z0-9.]', ''
$sam = $base; $n = 2
while (Get-ADUser -Filter "SamAccountName -eq '$sam'") { $sam = "$base$n"; $n++ }

# 2. Random temporary password (16 characters, meets complexity)
$chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789!@#$%'
$temp  = 'Tmp' + (-join (1..10 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })) + 'a7!'

# 3. Create the account
$homeDir = "\\FS01\Home$\$sam"
$params = @{
    Name = "$FirstName $LastName"; GivenName = $FirstName; Surname = $LastName
    DisplayName = "$FirstName $LastName"; SamAccountName = $sam
    UserPrincipalName = "$sam@$($domain.DNSRoot)"
    Title = $Title; Department = $Department; Company = 'Dandan'
    Path = "OU=$Department,OU=Users,OU=Dandan,$dn"
    HomeDrive = 'H:'; HomeDirectory = $homeDir
    AccountPassword = (ConvertTo-SecureString $temp -AsPlainText -Force)
    ChangePasswordAtLogon = $true; Enabled = $true
}
if ($Manager) { $params.Manager = (Get-ADUser $Manager).DistinguishedName }
New-ADUser @params
Write-Host "[1/3] Created $sam in $Department" -ForegroundColor Green

# 4. Department group
Add-ADGroupMember -Identity "gg_$Department" -Members $sam
Write-Host "[2/3] Added to gg_$Department" -ForegroundColor Green

# 5. Private home folder on FS01
$user = Get-ADUser $sam
New-Item -ItemType Directory -Path $homeDir -Force | Out-Null
icacls $homeDir /grant "*$($user.SID.Value):(OI)(CI)M" | Out-Null
Write-Host "[3/3] Home folder $homeDir" -ForegroundColor Green

# 6. Log it
Add-Content C:\Scripts\helpdesk.log "$(Get-Date -Format 'yyyy-MM-dd HH:mm')  ONBOARD  $sam  $Department  '$Title'  by $env:USERNAME"

[pscustomobject]@{
    Name = "$FirstName $LastName"; Username = $sam; Department = $Department
    Title = $Title; Manager = $Manager; HomeDrive = "H: -> $homeDir"; TempPassword = $temp
} | Format-List
