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
$trassirPassword = "пасс от робота с регика Trassir"

#пользователи которых нельзя трогать
$excludedUsers = @(
    "Admin", "Script", "Operator", "Demo", "user_add", 
    "robot.trassir", "robot.1c") 
    
#фильтр поиска групп с камерами в AD
$OUserversGroups = "OU=Servers, OU=Trassir, OU=Groups, DC=ваш домен, DC=ваш домен"

#фильтр поиска групп с камерами в AD
$OUusers = "OU=ProfitUsers, DC=ваш домен, DC=ваш домен"

#Сервер AD
$ADserver = "доменное имя домена"

#список пользователей на серверах
$usersOnServers = New-Object 'System.Collections.Generic.List[System.Object]'

#список пользователей AD с доступом к видеонаблюдению
$usersAD = GetAllUsers -OUserversGroups_ $OUserversGroups -OUusers_ $OUusers -ADserver_ $ADserver

#перебираю сетевые серверы в списке
foreach ($srvURI in $listOfServersUri) {
    #login для получения SID на сервере
    $jsonLogin = GetJSONfromTrassir -uri_ "$srvURI/login/" -usr_ $trassirUser -pass_ $trassirPassword

    #sid на текущем сервере
    $sid_ = $jsonLogin.sid

    #получение настроек пользователей на сервере
    $jsonUsers = GetJSONfromTrassir -uri_ "$srvURI/settings/users/" -sid_ $sid_

    #перебираю ID пользователей в ответе сервера
    foreach ($userID in $jsonUsers.subdirs) {          
        #получаю настройки каждого пользователя из списка
        $jsonUser = GetJSONfromTrassir -uri_ "$srvURI/settings/users/$userID/name" -sid_ $sid_

        #если пользователь не входит в список исключений и не содержится в списке пользователей серверов
        if ($jsonUser.value -and !$excludedUsers.Contains($jsonUser.value) -and !$usersOnServers.Contains($jsonUser.value)) {  
            #добавляем имя пользователя в список
            $usersOnServers.Add($jsonUser.value)
        }
    }
}

#сравниваю список пользователей из AD и пользователями на серверах
$compare_res = Compare-Object -ReferenceObject $usersAD -DifferenceObject $usersOnServers

#список с пользователями, отсутствующими на северах
$diff_users = New-Object 'System.Collections.Generic.List[System.Object]'

#перебираю пользователей и добавляю в список
foreach ($res in $compare_res) {
    if ($res.SideIndicator -eq "<=") {
        $diff_users.Add($res.InputObject)
    }
}

Write-Host "Пользователи которые есть в AD, но которых нет на регистраторах: " $diff_users
Write-Host ""

C:\указываем путь к скрипту для проверки созданного пользователя\CheckUser.ps1 -checkUserNames_ $diff_users

#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта FindNewUsers.ps1 $($watch.Elapsed)" 
