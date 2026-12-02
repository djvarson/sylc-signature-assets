<#
Deploys the SYLC email signature server-side (Exchange Online transport rules), so it is
added to mail sent from phones, web and desktop.

One rule per user, built from each user's Title and Mobile in Microsoft 365.
Users with no Title are skipped (shared mailboxes etc).

Usage (Exchange Online PowerShell or Azure Cloud Shell, after Connect-ExchangeOnline):
  .\Deploy-SYLCSignature.ps1 -AssetBaseUrl "https://YOUR-HOST/" -TestUser dale@sylcconstruction.com          # test on one user
  .\Deploy-SYLCSignature.ps1 -AssetBaseUrl "https://YOUR-HOST/"                                              # everyone
  .\Deploy-SYLCSignature.ps1 -AssetBaseUrl "https://YOUR-HOST/" -Remove                                      # delete all SYLC signature rules
#>
param(
  [Parameter(Mandatory)][string]$AssetBaseUrl,
  [string]$TestUser,
  [switch]$Remove
)
if (-not $AssetBaseUrl.EndsWith('/')) { $AssetBaseUrl += '/' }
$prefix = 'SYLC Signature - '

if ($Remove) {
  Get-TransportRule | Where-Object Name -like "$prefix*" | Remove-TransportRule -Confirm:$false
  Write-Host 'Removed all SYLC signature rules.'; return
}

$disclaimerText = 'This message is the property of SYLC Construction WA Group and/or its subsidiaries and/or affiliates and is intended only for the named recipient(s). Its contents (including any attachments) may be confidential, legally privileged or otherwise protected from disclosure by law. Unauthorised use, copying, distribution or disclosure of any of it may be unlawful and is strictly prohibited. We assume no responsibility to persons other than the intended named recipient(s) and do not accept liability for any errors or omissions which are a result of email transmission. If you have received this message in error, please notify the sender immediately by reply email and confirm that the original message and any attachments and copies have been destroyed and deleted from your system.'

function Build-Html($name,$title,$mobile,$email) {
  $A = $AssetBaseUrl
  $phoneRow = ''
  if ($mobile) {
    $digits = ($mobile -replace '[^\d+]','')
    if ($digits.StartsWith('0')) { $tel = '+61' + $digits.Substring(1) } else { $tel = $digits }
    $phoneRow = "<tr><td style=`"width:20px;vertical-align:middle`"><img src=`"${A}icon-phone.png`" width=`"20`" height=`"20`" alt=`"M`" style=`"display:block;border:0`"></td><td style=`"padding:0 10px;color:#B88D48`">|</td><td><a href=`"tel:$tel`" style=`"color:#1A1F36;text-decoration:none`">$mobile</a></td></tr>"
  }
@"
<table cellpadding="0" cellspacing="0" border="0" role="presentation" style="font-family:Montserrat,Arial,Helvetica,sans-serif;margin-top:16px"><tr><td style="padding-right:20px;vertical-align:middle"><a href="https://www.sylcconstruction.com"><img src="${A}sylc-logo.png" width="220" height="91" alt="SYLC Construction" style="display:block;border:0;width:220px;height:91px"></a></td><td style="padding-left:20px;border-left:2px solid #B88D48;vertical-align:middle"><div style="font-size:22px;line-height:27px;font-weight:bold;color:#121C4E">$name</div><div style="font-size:12px;line-height:18px;letter-spacing:3px;text-transform:uppercase;color:#B88D48;padding-bottom:8px">$($title.ToUpper())</div><table cellpadding="0" cellspacing="0" border="0" role="presentation" style="font-family:Montserrat,Arial,Helvetica,sans-serif;font-size:14px;line-height:26px;color:#1A1F36">$phoneRow<tr><td style="width:20px;vertical-align:middle"><img src="${A}icon-mail.png" width="20" height="20" alt="E" style="display:block;border:0"></td><td style="padding:0 10px;color:#B88D48">|</td><td><a href="mailto:$email" style="color:#1A1F36;text-decoration:none">$email</a></td></tr></table><img src="${A}mbawa-member.png" width="150" height="48" alt="Member, Master Builders WA" style="display:block;border:0;width:150px;height:48px;margin-top:8px"></td></tr></table><p style="max-width:560px;margin:16px 0 0;font-family:Arial,Helvetica,sans-serif;font-size:10px;line-height:14px;color:#888888">$disclaimerText</p>
"@
}

if ($TestUser) { $users = @(Get-User -Identity $TestUser) }
else { $users = Get-User -RecipientTypeDetails UserMailbox -ResultSize Unlimited }

foreach ($u in $users) {
  $email = $u.WindowsEmailAddress.ToString()
  if (-not $u.Title) { Write-Host "SKIP (no title): $email"; continue }
  $html = Build-Html $u.DisplayName $u.Title $u.MobilePhone $email
  $ruleName = "$prefix$email"
  $params = @{
    Name = $ruleName
    From = $email
    FromScope = 'InOrganization'
    ApplyHtmlDisclaimerText = $html
    ApplyHtmlDisclaimerLocation = 'Append'
    ApplyHtmlDisclaimerFallbackAction = 'Wrap'
    ExceptIfSubjectOrBodyContainsWords = @('SYLC Construction WA Group and/or its subsidiaries')
    Mode = 'Enforce'
    Comments = 'Server-side signature so it applies on mobile/web. Skips mail that already carries a pasted signature.'
  }
  if (Get-TransportRule -Identity $ruleName -ErrorAction SilentlyContinue) { Remove-TransportRule -Identity $ruleName -Confirm:$false }
  New-TransportRule @params | Out-Null
  Write-Host "OK: $ruleName"
}
