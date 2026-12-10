$watch = [System.Diagnostics.Stopwatch]::StartNew()
#запуск таймера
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

#удаляем модуль трассира
Remove-Module TrassirModule 
#импортируем модуль трасира
Import-Module -Name C:\DSSL\Desktop\PowerShell\Trassir\TrassirModule.psm1 -Force

$listOfServersUri = @(
    "https://nvr.rnd.pr-lg.ru:8080",
    "https://nvr-bat1.bat.pr-lg.ru:8080",
    "https://nvr-bat4.bat.pr-lg.ru:8080",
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
    "https://nvr.anp.pr-lg.ru:8080"
)

#пароль на SDK
$trassirSDKpassword = "Fsb8WncNc3oJWEmWOAQs"

#пользователи которых нельзя трогать
$excludedUsers = @("Admin", "Script", "Operator", "Demo", "user_add", "robot.trassir","m.shekhovtsov", "s.soyusnov", "n.yushka") 

#провер¤емый пользователь
$changeUserName = "k.derii"

#новый пароль
$newPass = "qu8hpXPhq"

#хеш-таблица с изменёнными пользовател¤ми
$changeUsers = @{}
$changeUsers.Add("user", "password")

function ChangePassword {
    param (
        $UserName_,
        $newPass_,
        $exUsers_,
        $uri_,
        $SDKsid_
    )
    #получение настроек пользователей на сервере
    $jsonUsers_ = GetJSONfromTrassir -uri_ "$uri_/settings/users/" -sid_ $SDKsid_

    #хеш-таблица пользователи на сервере с ID
    $srvUsers = @{}
    #перебираю ID пользователей в ответе сервера, заполн¤ю массив $srvUsers
    foreach ($userID in $jsonUsers_.subdirs) {          
        #получаю настройки каждого пользовател¤ из списка
        $jsonUser = GetJSONfromTrassir -uri_ "$uri_/settings/users/$userID/name" -sid_ $SDKsid_  

        #если пользователь не входит в список исключений
        if ($jsonUser.value -and !$exUsers_.Contains($jsonUser.value)) {           
            #формирую массив пользователей c их ID 
            $srvUsers.Add($jsonUser.value, $userID)
        }
    }

    #Eсли пользователь есть на сервере - мен¤ю ему пароль
    if ($srvUsers.Contains($UserName_)) {
        #URI дл¤ изменени¤ парол¤        
        $sURI = $uri_ + "/settings/users/" + $($srvUsers[$UserName_]) + "/password=" + $newPass_
        #мен¤ю пароль GET-запросом
        $res = GetJSONfromTrassir -uri_ $sURI -sid_ $SDKsid_

        if ( $res.success -eq 1) {
            Write-Host "Пользователю $UserName_ $($srvUsers[$UserName_]) изменён пароль на $newPass_ на сервере $uri_"
        }
        else {
            Write-Warning -Message "Пользователю $UserName_ $($srvUsers[$UserName_]) не удалось изменить пароль на $newPass_ на сервере $uri_"
        }
    }

    # return @($UserName_, $newPass_)
}

#перебираю сетевые серверы в списке
foreach ($srvURI in $listOfServersUri) {
    #login дл¤ получени¤ SID на сервере
    $jsonLogin = GetJSONfromTrassir -uri_ "$srvURI/login/" -sdkPass_ $trassirSDKpassword

    ChangePassword -UserName_ $changeUserName -newPass_ $newPass -exUsers_ $excludedUsers -uri_ $srvURI -SDKsid_ $jsonLogin.sid
}




#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
