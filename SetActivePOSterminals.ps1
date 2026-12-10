$watch = [System.Diagnostics.Stopwatch]::StartNew()
#Запуск таймера
$watch.Start()

Add-Type @"
    using System.Net;
    using System.Security.Cryptography.X509Certificates;
    public class TrustAllCertsPolicy : ICertificatePolicy {
        public bool CheckValidationResult(
            ServicePoint srvPoint, X509Certificate certificate,
            WebRequest request, int certificateProblem) {
            return true;
        }
    }
"@ -ea SilentlyContinue -wa SilentlyContinue  

[System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy
#https://stackoverflow.com/questions/50289236/powershell-connecting-to-a-rest-api-with-a-self-signed-cert/50295999

#удаляем модуль Трассира
Remove-Module TrassirModule 
#импортируем модуль трасира
Import-Module -Name C:\Users\m.shekhovtsov\Desktop\PowerShell\Trassir\TrassirModule.psm1 -Force

$listOfServersUri = @(
    #"https://nvr.rnd.pr-lg.ru:8080",
    "https://nvr-bat1.bat.pr-lg.ru:8080",
    "https://nvr-bat4.bat.pr-lg.ru:8080"<#,
    "https://nvr.krd.pr-lg.ru:8080",
    "https://nvr.krdldc.pr-lg.ru:8080",
    "https://nvr.st.pr-lg.ru:8080",
    "https://nvr.vlg.pr-lg.ru:8080",
    "https://nvr.kmv.pr-lg.ru:8080",
    "https://nvr.vrn.pr-lg.ru:8080",
    "https://nvr.msk.pr-lg.ru:8080",
    "https://nvr.ast.pr-lg.ru:8080",
    "https://nvr.nvr.pr-lg.ru:8080",
    "https://nvr.sch.pr-lg.ru:8080",
    "https://nvr.smf.pr-lg.ru:8080",
    "https://nvr.mkp.pr-lg.ru:8080",
    "https://nvr.vkz.pr-lg.ru:8080",
    "https://nvr.mhk.pr-lg.ru:8080",
    "https://nvr.krp.pr-lg.ru:8080",
    "https://nvr.rnd.belorus.pr-lg.ru:8080",
    "https://nvr.rnd.dovator.pr-lg.ru:8080",
    "https://nvr.anp.pr-lg.ru:8080"#>

)

#учётная запись пользователя робота
$trassirUser = "robot.trassir"
$trassirPassword = "WZ6n7PewI35"



foreach ($uri_ in $listOfServersUri) {

    #login для получения SID на сервере
    $jsonLogin = GetJSONfromTrassir -uri_ "$uri_/login/" -usr_ $trassirUser -pass_ $trassirPassword

    $sid_ = $jsonLogin.sid

    #получение настроек пользователей на сервере
    $jsonTerminals = GetJSONfromTrassir -uri_ "$uri_/settings/pos_folder2/terminals/" -sid_ $sid_

    #хеш-таблица пользователи на сервере с ID
    #$srvUsers = New-Object 'System.Collections.Generic.List[System.Object]'
    #перебираю ID пользователей в ответе сервера, заполняю массив $srvUsers
    foreach ($terminalID in $jsonTerminals.subdirs) {          
        #получаю настройки каждого пользователя из списка
        $jsonTerminalIP = GetJSONfromTrassir -uri_ "$uri_/settings/pos_folder2/terminals/$terminalID/ip_address" -sid_ $sid_
        $jsonTerminalName = GetJSONfromTrassir -uri_ "$uri_/settings/pos_folder2/terminals/$terminalID/name" -sid_ $sid_ 

        Write-Host $jsonTerminalName.value $jsonTerminalIP.value

        
        $srvURI = "$uri_/settings/pos_folder2/terminals/$terminalID" + "/?sid=" + $sid_

        #параметр ACL, передающийся в теле запроса
        $body = 'ip_address='

        #POST запрос на установку базовых прав (экспорт архива, экспорт архива без размытия)
        $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body $body


        $jsonTerminalIP = GetJSONfromTrassir -uri_ "$uri_/settings/pos_folder2/terminals/$terminalID/ip_address" -sid_ $sid_
        $jsonTerminalName = GetJSONfromTrassir -uri_ "$uri_/settings/pos_folder2/terminals/$terminalID/name" -sid_ $sid_ 

        Write-Host $jsonTerminalName.value $jsonTerminalIP.value
        Write-Host

    }

}
#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
