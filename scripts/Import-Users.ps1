# Import-Users.ps1 - bulk-creates employees and sets their home drive (run on the domain controller)
$CompanyOU = 'Dandan'
$domain    = Get-ADDomain
$dn        = $domain.DistinguishedName

$users = @"
FirstName,LastName,Department,Title
Eleanor,Whitfield,Management,Managing Partner
Marcus,Chen,Management,Partner
Priya,Raman,Management,Operations Manager
David,Okafor,Management,Office Manager
Sofia,Martinez,HR,HR Manager
James,Thornton,HR,HR Generalist
Aisha,Rahman,HR,Recruiter
Kevin,Doyle,HR,Payroll Coordinator
Rachel,Kim,Finance,Finance Manager
Tom,Becker,Finance,Senior Accountant
Lina,Haddad,Finance,Staff Accountant
Omar,Siddiqui,Finance,Staff Accountant
Grace,Liu,Finance,Accounts Payable Clerk
Daniel,Novak,Sales,Sales Manager
Hannah,Brooks,Sales,Account Executive
Luis,Fernandez,Sales,Account Executive
Mei,Tanaka,Sales,Account Executive
Ryan,Gallagher,Sales,Sales Representative
Fatima,Noor,Sales,Sales Representative
Ethan,Clarke,Sales,Sales Coordinator
Zoe,Anderson,Sales,Client Success Specialist
Nathan,Price,IT,IT Manager
Arjun,Mehta,IT,Help Desk Technician
Bianca,Rossi,IT,Help Desk Technician
"@ | ConvertFrom-Csv

$password = Read-Host 'Initial password for new users (12+ characters, complex)' -AsSecureString
$created = 0; $skipped = 0

foreach ($u in $users) {
    # Username format: first initial + last name, e.g. r.kim
    $sam = ($u.FirstName.Substring(0,1) + '.' + $u.LastName).ToLower()

    if (Get-ADUser -Filter "SamAccountName -eq '$sam'") {
        Write-Host "skipped  $sam (already exists)" -ForegroundColor DarkGray
        $skipped++
        continue
    }

    New-ADUser -Name "$($u.FirstName) $($u.LastName)" `
        -GivenName $u.FirstName -Surname $u.LastName `
        -DisplayName "$($u.FirstName) $($u.LastName)" `
        -SamAccountName $sam -UserPrincipalName "$sam@$($domain.DNSRoot)" `
        -Title $u.Title -Department $u.Department -Company 'Dandan' `
        -Path "OU=$($u.Department),OU=Users,OU=$CompanyOU,$dn" `
        -HomeDrive 'H:' -HomeDirectory "\\FS01\Home$\$sam" `
        -AccountPassword $password -ChangePasswordAtLogon $true -Enabled $true

    Add-ADGroupMember -Identity "gg_$($u.Department)" -Members $sam
    Write-Host ("created  {0,-14} {1,-11} {2}" -f $sam, $u.Department, $u.Title) -ForegroundColor Green
    $created++
}

# Give accounts created by hand a home drive too
Get-ADUser -Filter * -SearchBase "OU=Users,OU=$CompanyOU,$dn" -Properties HomeDirectory |
    Where-Object { -not $_.HomeDirectory } | ForEach-Object {
        Set-ADUser $_ -HomeDrive 'H:' -HomeDirectory "\\FS01\Home$\$($_.SamAccountName)"
        Write-Host "home dir set for $($_.SamAccountName)" -ForegroundColor Cyan
    }

Write-Host "`nDone. Created: $created   Skipped: $skipped" -ForegroundColor Yellow
