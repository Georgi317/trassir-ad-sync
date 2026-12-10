param (
    [AllowNull()]
    [string[]]$checkUserNames_ = @()
)

#если параметр прилетел пустым 
if ("" -eq $checkUserNames_) {
    $checkUserNames = @(
        "пользователь которого хотим проверить"
    )
}
else {
    $checkUserNames = $checkUserNames_
}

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
Import-Module -Name C:\Укажите путь к модулю\TrassirModule.psm1 -Force

$listOfServersUri = @(
    "https://ВАШ IP ИЛИ DNS регистратора Trassir:8080"

)

#учётная запись пользователя робота
$trassirUser = "robot.trassir"
$trassirPassword = "пасс робота"

#пользователи которых нельзя трогать
$excludedUsers = @(
    "Admin", "Script", "Operator", "Demo", "user_add", 
    "robot.trassir", "robot.1c") 
    
#фильтр поиска групп с камерами в AD
$OUserversGroups = "OU=Servers, OU=Trassir, OU=Groups, DC=profit, DC=local"

#фильтр поиска групп с правами на камеры в AD
$OUchannelsRightsGroups = "OU=ChannelsRights, OU=Trassir, OU=Groups, DC=ваш домен, DC=ваш домен"

#фильтр поиска групп с правами на модули в AD
$OUmodulesRightsGroups = "OU=Modules, OU=Trassir, OU=Groups, DC=ваш домен, DC=ваш домен"

#фильтр поиска групп с камерами в AD
$OUusers = "OU=ProfitUsers, DC=ваш домен, DC=ваш домен"

#Сервер AD
$ADserver = "Ваш домен"

if ($checkUserNames -ne "") {

    Write-Host "Пользователи для проверки " $checkUserNames

    #список всех пользователей с доступами к каналам
    $userAllowedChannels = GetAllUsersWithAllowedChannels -OUserversGroups_ $OUserversGroups -OUusers_ $OUusers -ADserver_ $ADserver
    Write-Host "Получено "  $userAllowedChannels.Keys.Count  " пользователей с доступами к каналам видеонаблюдения"

    #cписок всех пользователей с дополнительными доступами каналам
    $usersWithAdditionalRights = GetAllUsersWithAdditionalRights -OUchannelRightsGroup_ $OUchannelsRightsGroups -OUusers_ $OUusers -ADserver_ $ADserver
    Write-Host "Получено "  $usersWithAdditionalRights.Keys.Count  " пользователей с дополнительными правами на каналы"

    #список всех пользователей с доступами к модулям
    $userAllowedModules = GetAllUsersWithAllowedChannels -OUserversGroups_ $OUmodulesRightsGroups -OUusers_ $OUusers -ADserver_ $ADserver
    Write-Host "Получено "  $userAllowedModules.Keys.Count  " пользователей с правами на модули ActivePos, AutoVMS и т.д."

    #ассоциативный массив пользователей созданных за время работы скрипта
    $newUsers = @{}
    $newUsers.Add("user", "password")

    #перебираю сетевые серверы в списке
    foreach ($srvURI in $listOfServersUri) {
        #login для получения SID на сервере
        $jsonLogin = GetJSONfromTrassir -uri_ "$srvURI/login/" -usr_ $trassirUser -pass_ $trassirPassword

        #получаю GUID серверов
        $subSrvGuids = GetServersGuids -uri_ $srvURI -sid_ $jsonLogin.sid -usr_ $trassirUser -pass_ $trassirPassword

        Write-Output ""
        Write-Output "Servers GUIDS" $subSrvGuids

        #перебираю пользователей в массиве
        foreach ($checkUserName in $checkUserNames) {
            $newUsers = CheckUserOnServer -chkUserName_ $checkUserName -uri_ $srvURI -srvGuids_ $subSrvGuids -sid_ $jsonLogin.sid -newUsers_ $newUsers -exUsers_ $excludedUsers -userAllowedChannels_ $userAllowedChannels -usersWithAdditionalRights_ $usersWithAdditionalRights -userAllowedModules_ $userAllowedModules -ADserver_ $ADserver
        }
    }

    Write-Output " "
    Write-Output "Пользователи, созданные за время выполнения скрипта" $newUsers

}
else {
    Write-Host "Нет пользователей для проверки"
}

#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта CheckUser.ps1 $($watch.Elapsed)" 
