$watch = [System.Diagnostics.Stopwatch]::StartNew()
#Запуск таймера
$watch.Start()

#удаляем модуль Трассира
Remove-Module TrassirModule
#импортируем модуль трасира
Import-Module -Name C:\Укажите путь к модулю\TrassirModule.psm1 -Force

#массив с UID серверов
$listOfServersUri = @(
  "https://ВАШ IP ИЛИ DNS регистратора Trassir:8080"
)

$trassirSDKpassword = "Fsb8WncNc3oJWEmWOAQs"

$OUServers = "OU=Servers,OU=Trassir,OU=Groups,DC=ваш домен,DC=ваш домен"

$OUModules = "OU=Modules,OU=Trassir,OU=Groups,DC=ваш домен,DC=ваш домен"

#Сервер AD
$ADserver = "укажите сервер AD"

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

#перебираю сетевые серверы в списке
foreach ($srvURI in $listOfServersUri) {
    Write-Host $srvURI 
    
    #создаю группы для сервера из списка
    CreateGroupsByChannels -srvUri_ $srvURI -sdkPass_ $trassirSDKpassword -OUsrv_ $OUServers -OUmod_ $OUModules -ADserver_ $ADserver
    
    Write-Host " "    
}

#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
