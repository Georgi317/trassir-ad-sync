$watch = [System.Diagnostics.Stopwatch]::StartNew()
#Запуск таймера
$watch.Start() 

#удаляем модуль Трассира
Remove-Module TrassirModule
#импортируем модуль трасира
Import-Module -Name C:\Укажите путь к модулю\TrassirModule.psm1 -Force

#фильтр поиска групп со всеми объектами трассира в AD
$OUserversGroups = "OU=Trassir,OU=Groups,DC=ваш домен,DC=ваш домен"

#фильтр поиска групп с камерами в AD
$OUusers = "OU=ProfitUsers,DC=ваш домен,DC=ваш домен"

#Сервер AD
$ADserver = "доменное имя вашего домена"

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

###################################################
#Получение всех пользователей с группами из AD
#####################################################
# Получает все группы в которых есть права у пользователей
#Получает всех пользователей AD 
#Собирает в хеш-таблицу с именами пользоватлей и группами
######################################################
#$OUserversGroups_ - путь к OU с группами камер
#$OUusers_ - путь к OU с пользователями
#$ADserver_ - Сервер AD
function GetAllUsersWithADTrassirGroups {
    param
    (            
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $OUserversGroups_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $OUusers_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $ADserver_
    )

    #запрос всех групп с доступом к каналам камер в Trassir
    $trassirChannelsGroups = Get-ADGroup -Server $ADserver_ -Filter * -SearchBase $OUserversGroups_  | Select-Object -ExpandProperty Name

    #все пользователи AD
    $allUsers = Get-ADUser  -Server $ADserver_ -Filter *  -SearchBase $OUusers_ -Properties title

    #перебираю всех пользователей
    foreach ($user in $allUsers) {

        #все группы пользователя с подгруппами 
        $userGroup = Get-ADGroup -LDAPFilter ("(member:1.2.840.113556.1.4.1941:={0})" -f $user.DistinguishedName) | Select-Object -ExpandProperty Name

        #перебираю группы пользователя
        foreach ($gr in $userGroup) {
            #сравниваю группы пользователей с группами из списка с доступом к трассиру
            if ($trassirChannelsGroups -contains $gr) { 
                $str = $user.Name + ";" + $user.title + ";" + $gr + ";"
                Write-Host $str 
            }
        }

    }

}

GetAllUsersWithADTrassirGroups -OUserversGroups_ $OUserversGroups -OUusers_ $OUusers -ADserver_ $ADserver

