$watch = [System.Diagnostics.Stopwatch]::StartNew()
#Запуск таймера
$watch.Start() 

Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Запущен скрипт обновления прав"

#удаляем модуль Трассира
Remove-Module TrassirModule
#импортируем модуль трасира
Import-Module -Name C:\Users\m.shekhovtsov\Desktop\PowerShell\Trassir\TrassirModule.psm1 -Force

#массив с URI серверов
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

#учётная запись на серверы
$trassirUser = "robot.trassir"
$trassirPassword = "WZ6n7PewI35"

#пользователи которых нельзя трогать
$excludedUsers = @(
    "Admin", "Script", "Operator", "Demo", "user_add", 
    "robot.trassir", "robot.1c",
    "s.soyusnov", "n.yushka",
    "m.shekhovtsov", 
    "g.legutin", "a.khodanov", "an.novikov", "d.pavlenko")  

#фильтр поиска групп с камерами в AD
$OUserversGroups = "OU=Servers,OU=Trassir,OU=Groups,DC=profit,DC=local"

#фильтр поиска групп с правами на камеры в AD
$OUchannelsRightsGroups = "OU=ChannelsRights,OU=Trassir,OU=Groups,DC=profit,DC=local"

#фильтр поиска групп с правами на модули в AD
$OUmodulesRightsGroups = "OU=Modules,OU=Trassir,OU=Groups,DC=profit,DC=local"

#фильтр поиска групп с камерами в AD
$OUusers = "OU=ProfitUsers,DC=profit,DC=local"

#Сервер AD
$ADserver = "DC2019"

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

#список всех пользователей с доступами к каналам
$userAllowedChannels = GetAllUsersWithAllowedChannels -OUserversGroups_ $OUserversGroups -OUusers_ $OUusers -ADserver_ $ADserver
Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Получено " $userAllowedChannels.Keys.Count " пользователей с доступами к каналам видеонаблюдения" -ForegroundColor Green

#cписок всех пользователей с дополнительными доступами каналам
$usersWithAdditionalRights = GetAllUsersWithAdditionalRights -OUchannelRightsGroup_ $OUchannelsRightsGroups -OUusers_ $OUusers -ADserver_ $ADserver
Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Получено "  $usersWithAdditionalRights.Keys.Count  " пользователей с дополнительными правами на каналы" -ForegroundColor Green

#список всех пользователей с доступами к модулям
$userAllowedModules = GetAllUsersWithAllowedChannels -OUserversGroups_ $OUmodulesRightsGroups -OUusers_ $OUusers -ADserver_ $ADserver
Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Получено " + $userAllowedModules.Keys.Count  " пользователей с правами на модули ActivePos, AutoVMS и т.д." -ForegroundColor Green

#перебираю сетевые серверы в списке
foreach ($srvURI in $listOfServersUri) {
    Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") $srvURI 

    #login для получения SID на сервере
    $jsonLogin = GetJSONfromTrassir -uri_ "$srvURI/login/" -usr_ $trassirUser -pass_ $trassirPassword

    #получаю GUID серверов
    $subSrvGuids = GetServersGuids -uri_ $srvURI -usr_ $trassirUser -pass_ $trassirPassword -sid_ $jsonLogin.sid

    #устанавливаю права на пользователей
    UpdateUsersACL -excludedUsers_ $excludedUsers -uri_ $srvURI -srvGuids_ $subSrvGuids -sid_ $jsonLogin.sid -userAllowedChannels_ $userAllowedChannels -usersWithAdditionalRights_ $usersWithAdditionalRights -userAllowedModules_ $userAllowedModules -ADserver_ $ADserver 
}

#Остановка таймера
$watch.Stop() 
Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Время выполнения скрипта $($watch.Elapsed)" 
