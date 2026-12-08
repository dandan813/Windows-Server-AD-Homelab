# Create-HomeFolders.ps1 - creates a private H: drive folder for every user (run on FS01)
Install-WindowsFeature RSAT-AD-PowerShell | Out-Null
Import-Module ActiveDirectory

$homeRoot = 'E:\Home'
New-Item -ItemType Directory -Path $homeRoot -Force | Out-Null

# Root: admins full control; users can only see the root folder itself
icacls $homeRoot /inheritance:r /grant:r "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-544:(OI)(CI)F" "DANDAN\Domain Admins:(OI)(CI)F" "DANDAN\Domain Users:(RX)" | Out-Null

if (-not (Get-SmbShare -Name 'Home$' -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name 'Home$' -Path $homeRoot -FullAccess 'DANDAN\Domain Admins' `
        -ChangeAccess 'Authenticated Users' -FolderEnumerationMode AccessBased | Out-Null
    Write-Host 'Created hidden share \\FS01\Home$' -ForegroundColor Green
}

$users = Get-ADUser -Filter * -SearchBase 'OU=Users,OU=Dandan,DC=dandan,DC=local' -Properties HomeDirectory |
         Where-Object HomeDirectory

foreach ($u in $users) {
    $path = Join-Path $homeRoot $u.SamAccountName
    New-Item -ItemType Directory -Path $path -Force | Out-Null
    icacls $path /grant "*$($u.SID.Value):(OI)(CI)M" | Out-Null    # only this user gets access
    Write-Host "home folder: $path" -ForegroundColor Green
}
Write-Host "`nDone: $($users.Count) home folders." -ForegroundColor Yellow
