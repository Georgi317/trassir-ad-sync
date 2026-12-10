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
    #"https://nvr.rnd.pr-lg.ru:8080"#,
    "https://nvr-bat1.bat.pr-lg.ru:8080"#,
    #"https://nvr-bat4.bat.pr-lg.ru:8080"#,
    #"https://nvr.krd.pr-lg.ru:8080",
    #"https://nvr.krdldc.pr-lg.ru:8080",
    #"https://nvr.st.pr-lg.ru:8080",
    #"https://nvr.vlg.pr-lg.ru:8080",
    #"https://nvr.kmv.pr-lg.ru:8080",
    #"https://nvr.vrn.pr-lg.ru:8080",
    #"https://nvr.msk.pr-lg.ru:8080",
    #"https://nvr.ast.pr-lg.ru:8080",
    #"https://nvr.nvr.pr-lg.ru:8080",
    #"https://nvr.sch.pr-lg.ru:8080",
    #"https://nvr.smf.pr-lg.ru:8080",
    #"https://nvr.mkp.pr-lg.ru:8080",
    #"https://nvr.vkz.pr-lg.ru:8080",
    #"https://nvr.mhk.pr-lg.ru:8080",
    #"https://nvr.krp.pr-lg.ru:8080",
    #"https://nvr.rnd.belorus.pr-lg.ru:8080",
    #"https://nvr.rnd.dovator.pr-lg.ru:8080"
)

#пароль на SDK
$trassirSDKpassword = "Fsb8WncNc3oJWEmWOAQs"

#пользователи которых нельзя трогать
$excludedUsers = @(
    "Admin", "Script", "Operator", "Demo", "user_add", 
    "robot.trassir", "robot.1c",
    "s.soyusnov", "n.yushka",
    "m.shekhovtsov", 
    "g.legutin", "a.khodanov", "an.novikov", "d.pavlenko")  

#хеш-таблица с изменёнными пользователями
$changeUsers = @{}
$changeUsers.Add("user", "password")

#удаляет пользователей с сервера Trassir с пустыми правами
function DisableAllUsers {
    param (
        $exUsers_,
        $uri_,
        $SDKsid_
    )
    #получение настроек пользователей на сервере
    $jsonUsers_ = GetJSONfromTrassir -uri_ "$uri_/settings/users/" -sid_ $SDKsid_

    #хеш-таблица пользователи на сервере с ID
    $srvUsers = @{}
    #перебираю ID пользователей в ответе сервера, заполняю массив $srvUsers
    foreach ($userID in $jsonUsers_.subdirs) {          
        #получаю настройки каждого пользователя из списка
        $jsonUser = GetJSONfromTrassir -uri_ "$uri_/settings/users/$userID/name" -sid_ $SDKsid_  

        #если пользователь не входит в список исключений
       # if ($jsonUser.value -and !$exUsers_.Contains($jsonUser.value)) {           
            #формирую массив пользователей c их ID 
            $srvUsers.Add($jsonUser.value, $userID)
        #}


        $jsonEnRemote = GetJSONfromTrassir -uri_ "$uri_/settings/users/$userID/enable_remote" -sid_ $SDKsid_  

        Write-Host $jsonUser.value $jsonEnRemote.value
    }

    #перебираю пользователей сервера
    foreach ($srvUser in $srvUsers.Keys) {
        #$srvURI = $uri_ + "/settings/users/" + $($srvUsers[$srvUser]) # + "/?sid=" + $SDKsid_

        #POST запрос на установку прав локального подключения
        #$res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "enable_local=0"

        #POST запрос на установку прав web подключения
        #$res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "enable_web=0"

        #POST запрос на установку прав web подключения
        #$res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "enable_remote=0"

       # Write-Host "Пользователь $srvUser" 

    }
}

#перебираю сетевые серверы в списке
foreach ($srvURI in $listOfServersUri) {
    #login для получения SID на сервере
    $jsonLogin = GetJSONfromTrassir -uri_ "$srvURI/login/" -sdkPass_ $trassirSDKpassword

    Write-Output $srvURI
    DisableAllUsers -exUsers_ $excludedUsers -uri_ $srvURI -SDKsid_ $jsonLogin.sid

    Write-Output " "
}

#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
