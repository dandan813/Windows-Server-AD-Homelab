# Windows Server 2025 & Active Directory Home Lab

I built a small-business Windows domain from scratch in VMware Workstation: a domain controller running AD DS, DNS and DHCP, a file server with department shares, Group Policy security controls, Windows LAPS, and a Windows 11 workstation. Then I tested every rule by logging in as different employees. User provisioning, onboarding and health reporting are automated with PowerShell.

## Lab environment

| VM | OS | Role | IP |
|---|---|---|---|
| DOMAIN1 | Windows Server 2025 Datacenter | Domain controller: AD DS, DNS, DHCP | 192.168.10.10 (static) |
| FS01 | Windows Server 2025 Datacenter | File server, department shares, home drives | 192.168.10.11 (static) |
| CLIENT01 | Windows 11 Education | Domain-joined employee workstation | DHCP (.100–.200) |

**Domain:** `dandan.local` · **Network:** `192.168.10.0/24` (VMware NAT, VMware DHCP disabled) · **Host:** 8 GB RAM laptop

```mermaid
flowchart TB
    internet((Internet)) --- nat["VMware NAT gateway<br/>192.168.10.2"]
    nat --- lan[["Lab network 192.168.10.0/24"]]
    lan --- dc["DOMAIN1 · 192.168.10.10<br/>AD DS · DNS · DHCP"]
    lan --- fs["FS01 · 192.168.10.11<br/>File server"]
    lan --- client["CLIENT01 · DHCP<br/>Windows 11 Education"]
```

## What I built

### Active Directory
- New forest `dandan.local` with a custom OU structure (Admins, Computers → Servers/Workstations, Groups → Global/DomainLocal, Users → one OU per department, Disabled Users, Service Accounts)
- New computers automatically land in the Workstations OU (`redircmp`)
- **AGDLP group model:** department global groups (`gg_Finance`) nested into domain local permission groups (`dl_share_finance_rw` / `_ro`)
- Separate admin account (`adm.dan`) instead of using the built-in Administrator
- 25 employees across 5 departments (Management, HR, Finance, Sales, IT)
- AD Recycle Bin enabled

![OU structure](screenshots/ou-structure.png)
![Group nesting](screenshots/group-nesting.png)

### DNS and DHCP
- AD-integrated forward and reverse lookup zones, with forwarders for internet names
- DHCP scope `192.168.10.100–200` handing out gateway, DNS server and domain name, with dynamic DNS updates

![DNS zones](screenshots/dns-manager-zone.png)
![DNS forwarders](screenshots/dns-forwarders.png)
![DHCP scope](screenshots/dhcp-scope.png)

### File server (FS01)
- Separate 40 GB data disk for shared files
- `\\FS01\Departments`: one folder per department, permissions set with NTFS using the domain local groups
  - Each department can modify its own folder, Management can read every department, everyone else is denied
- **Access-based enumeration:** users only see folders they can open
- `\\FS01\Public`, plus a private H: home drive for every user on hidden share `\\FS01\Home$`
- Share permissions kept broad, NTFS does the real access control

![NTFS permissions](screenshots/ntfs-permissions.png)

### Group Policy

| GPO | Linked to | What it does |
|---|---|---|
| Default Domain Policy | Domain | 12-character complex passwords, 24 history, 90-day max age, lockout after 5 bad attempts for 15 min |
| USR - Drive Mappings | All users | Maps S: (Departments) and P: (Public) |
| USR - Block USB Storage | HR, Finance, Sales, Management | Denies all removable storage |
| USR - Restrict Control Panel and CMD | HR, Finance, Sales, Management | Blocks Control Panel/Settings and Command Prompt |
| CMP - Logon Banner | All computers | Legal "Authorized Use Only" notice before logon |
| CMP - Windows LAPS | All computers | Unique 15-character local admin password per PC, rotated every 30 days and stored in AD |

IT staff are deliberately left out of the restrictions by linking those GPOs only to the other department OUs.

![GPO overview](screenshots/gpmc-overview.png)
![Password policy](screenshots/password-policy.png)

### Testing on CLIENT01
I logged in as employees from different departments to prove each rule works:

| Test | Result |
|---|---|
| Sales user opens S: | Sees **only** the Sales folder (access-based enumeration) |
| Read-only manager tries to create a file in Finance | Access denied |
| Sales user opens Control Panel | Blocked by policy |
| Applied GPOs for a Sales user | Drive Mappings, Block USB, Restrict Control Panel and CMD |
| LAPS | CLIENT01's local admin password is stored in AD |

![GPO results](screenshots/gpresult.png)
![Only Sales visible](screenshots/abe-sales-only.png)
![Access denied](screenshots/access-denied.png)
![Control Panel blocked](screenshots/control-panel-blocked.png)
![LAPS password](screenshots/laps-passwords.png)

### PowerShell automation

| Script | Runs on | What it does |
|---|---|---|
| [Import-Users.ps1](scripts/Import-Users.ps1) | DOMAIN1 | Bulk-creates employees into the right OU and group, sets their H: drive, skips existing accounts |
| [Create-HomeFolders.ps1](scripts/Create-HomeFolders.ps1) | FS01 | Creates the hidden `Home$` share and a private folder for every user |
| [New-Employee.ps1](scripts/New-Employee.ps1) | DOMAIN1 | One-command onboarding: unique username, OU, group, manager, home folder, temporary password, log entry |
| [Get-ADHealthReport.ps1](scripts/Get-ADHealthReport.ps1) | DOMAIN1 | HTML report: user counts, locked/disabled accounts, DCs, FSMO roles, group sizes, dcdiag |

![Bulk import](screenshots/import-users.png)
![New employee](screenshots/new-employee-script.png)
![Health report](screenshots/health-report.png)

## Build process

| Step | Screenshot |
|---|---|
| VMware NAT network with VMware's DHCP turned off | ![NAT network](screenshots/nat-network.png) |
| Static IP on the domain controller | ![Static IP](screenshots/ipconfig-static.png) |
| Domain controller promotion: review options | ![Promote review](screenshots/promote-review.png) |
| Domain controller promotion: prerequisites passed | ![Prerequisites passed](screenshots/prereq-passed.png) |

## Problems I ran into

| Problem | Cause | Fix |
|---|---|---|
| FS01 couldn't resolve the domain controller's name | The domain controller VM was powered off, and it is the only DNS server | Always start the DC first and shut it down last. A second DC would remove this single point of failure |
| Creating a `Computers` OU failed with "name already in use" | I created it directly under the domain, next to the built-in `Computers` container | Created a top-level company OU (`Dandan`) and built every OU inside it |
| Couldn't move or delete an OU I created in the wrong place | "Protect from accidental deletion" also blocks moves | Turned on Advanced Features, unticked protection on the Object tab, moved it, re-enabled protection |
| `redircmp` failed with "unable to modify the wellKnownObjects attribute" | The OU path I typed didn't match the real distinguished name | Copied the exact `distinguishedName` from the Attribute Editor tab |
| Effective Access showed no access for the Finance manager | The department global groups were empty: users were never added to them, so the AGDLP chain was broken | Found it with `Get-ADGroupMember`, added users to their `gg_` groups |
| Finance permissions briefly applied to the parent Departments folder | Added the DL groups to the wrong folder | Removed them from the parent, re-granted on Finance with `icacls` |
| Client didn't get DC01 as its DNS server | VMware's built-in DHCP was competing with the domain DHCP server | Disabled DHCP on VMnet8, renewed the lease |
| "Not enough physical memory" with 3 VMs on 8 GB RAM | Each VM had 4 GB | Ran the DC at 2 GB, FS01 at 1.5 GB, and the client at 3 GB (4 GB only during Windows 11 setup) |
| Opening `\\FS01\Departments\Finance` as a Sales user said "check the spelling" instead of "access denied" | Access-based enumeration hides the folder completely | Expected behaviour: the folder is invisible to users without access |
| Blocking CMD still left PowerShell open to restricted users | The CMD policy only covers cmd.exe | Noted that AppLocker is the proper production control for blocking applications <!-- if you added the "Don't run specified Windows applications" block for powershell.exe, say so here --> |
| PowerShell said my script "is not recognized" | Notepad saved it as `.ps1.txt` | Saved with "All Files" as the type / renamed the file |

## Skills demonstrated
Windows Server 2025 · Active Directory Domain Services · DNS · DHCP · Group Policy · NTFS & SMB share permissions · Access-based enumeration · Windows LAPS · PowerShell · VMware Workstation · Troubleshooting and documentation
