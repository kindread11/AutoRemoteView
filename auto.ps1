$engine    = "elmcad.engine.com"
$vm_id     = "1864c25f-682b-40f7-8188-c6b27bd6977e"
$console_id= "7370696365"
$username  = "admin@internal"
$password  = "engine1234"

$baseVv    = "C:\kiosk\console.vv"             # Web UI에서 받아서 저장한 원본 vv
$vvFile    = "$env:TEMP\console.vv"
$remote_viewer = "C:\Program Files\VirtViewer v9.0-256\bin\remote-viewer.exe"

# === SSL 검증 끄기 (PS 5.1 호환) ===
add-type @"
using System.Net;
using System.Security.Cryptography.X509Certificates;
public class TrustAllCertsPolicy : ICertificatePolicy {
    public bool CheckValidationResult(
        ServicePoint srvPoint, X509Certificate certificate,
        WebRequest request, int certificateProblem) {
        return true;
    }
}
"@
[System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy

# 1) 토큰 발급
$body = @{
  grant_type = 'password'
  username   = $username
  password   = $password
  scope      = 'ovirt-app-api'
}
$tokenResp = Invoke-RestMethod -Uri "https://$engine/ovirt-engine/sso/oauth/token" -Method Post -Body $body -Headers @{Accept="application/json"}
$token = $tokenResp.access_token
if (-not $token) {
  Write-Error "토큰 발급 실패"
  exit 1
}

# 2) 티켓 발급 → password 값만 추출
$xml = "<action><ticket><expiry>120</expiry></ticket></action>"
$ticketResp = Invoke-RestMethod -Uri "https://$engine/ovirt-engine/api/vms/$vm_id/graphicsconsoles/$console_id/ticket" `
    -Headers @{Authorization="Bearer $token"} -Method Post -ContentType "application/xml" -Body $xml
$ticketPass = $ticketResp.action.ticket.value
if (-not $ticketPass) {
  Write-Error "티켓 발급 실패"
  exit 2
}

# 3) base.vv 읽어서 password= 줄 교체 후 새로운 vv 저장
(Get-Content $baseVv) -replace '^password=.*', "password=$ticketPass" | Out-File -Encoding ascii $vvFile

Write-Host "VV 파일 생성됨: $vvFile"

# 4) remote-viewer 실행
Start-Process -FilePath $remote_viewer -ArgumentList $vvFile
