@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion

:: ============================
:: 환경 설정
:: ============================
set "ENGINE_FQDN=elmcad.engine.com"
set "VM_ID=1864c25f-682b-40f7-8188-c6b27bd6977e"
set "CONSOLE_ID=7370696365"
set "USERNAME=admin@internal"
set "PASSWORD=engine1234"

set "BASE_VV=C:\kiosk\console.vv"   :: WebUI에서 받아 저장한 원본 vv
set "VV_FILE=%TEMP%\console.vv"
set "REMOTE_VIEWER=C:\Program Files\VirtViewer v9.0-256\bin\remote-viewer.exe"

set "TMP_DIR=%TEMP%\ovirt_vv"
if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"

set "TOKEN_JSON=%TMP_DIR%\token.json"
set "TICKET_XML=%TMP_DIR%\ticket.xml"
set "PASS_TXT=%TMP_DIR%\pass.txt"

:: ============================
:: 1) 토큰 발급
:: ============================
curl -ks -H "Accept: application/json" ^
  -d "grant_type=password&username=%USERNAME%&password=%PASSWORD%&scope=ovirt-app-api" ^
  "https://%ENGINE_FQDN%/ovirt-engine/sso/oauth/token" ^
  > "%TOKEN_JSON%"

:: access_token 추출 (PowerShell 호출)
for /f "usebackq tokens=* delims=" %%T in (`powershell -NoProfile -Command "$j=Get-Content -Raw '%TOKEN_JSON%' | ConvertFrom-Json; $j.access_token"`) do set "TOKEN=%%T"

if not defined TOKEN (
  echo [ERROR] access_token 추출 실패
  type "%TOKEN_JSON%"
  exit /b 1
)

:: ============================
:: 2) 티켓 발급 (password 얻기)
:: ============================
curl -ks -X POST ^
  -H "Authorization: Bearer %TOKEN%" ^
  -H "Content-Type: application/xml" ^
  -d "<action><ticket><expiry>120</expiry></ticket></action>" ^
  "https://%ENGINE_FQDN%/ovirt-engine/api/vms/%VM_ID%/graphicsconsoles/%CONSOLE_ID%/ticket" ^
  > "%TICKET_XML%"

powershell -NoProfile -Command ^
  "$xml=[xml](Get-Content -Raw '%TICKET_XML%'); $xml.action.ticket.value" ^
  > "%PASS_TXT%"

set "PASSWORD_VAL="
for /f "usebackq tokens=* delims=" %%P in ("%PASS_TXT%") do if not defined PASSWORD_VAL set "PASSWORD_VAL=%%P"

if not defined PASSWORD_VAL (
  echo [ERROR] ticket value 추출 실패
  type "%TICKET_XML%"
  exit /b 2
)

:: ============================
:: 3) base.vv의 password 교체 → console.vv
:: ============================
powershell -NoProfile -Command ^
  "(Get-Content '%BASE_VV%') -replace '^password=.*', 'password=%PASSWORD_VAL%' -replace '^fullscreen=.*', 'fullscreen=1' | Out-File -Encoding ascii '%VV_FILE%'"

echo [INFO] VV 파일 생성됨: %VV_FILE%

:: ============================
:: 4) Remote Viewer 실행
:: ============================
if not exist "%REMOTE_VIEWER%" (
  echo [ERROR] remote-viewer.exe 경로 확인 필요: "%REMOTE_VIEWER%"
  exit /b 3
)

"%REMOTE_VIEWER%" "%VV_FILE%"
