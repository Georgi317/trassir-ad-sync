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

#учётная запись пользователя робота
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
$OUserversGroups = "OU=Servers, OU=Trassir, OU=Groups, DC=profit, DC=local"

#фильтр поиска групп с камерами в AD
$OUusers = "OU=ProfitUsers, DC=profit, DC=local"

#Сервер AD
$ADserver = "DC2019.profit.local"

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

C:\Users\m.shekhovtsov\Desktop\PowerShell\Trassir\CheckUser.ps1 -checkUserNames_ $diff_users

#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта FindNewUsers.ps1 $($watch.Elapsed)" 
