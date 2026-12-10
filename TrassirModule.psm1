function GetJSONfromTrassir {
    param(
        $uri_ = "",
        $sdkPass_ = "", 
        $usr_ = "", 
        $pass_ = "", 
        $sid_ = ""
    )

    $link_ = $uri_

    if ($sdkPass_) {
        $link_ = $link_ + "?password=" + $sdkPass_
    }
    elseif ($usr_ -and $pass_) {
        $link_ = $link_ + "?username=" + $usr_ + "&password=" + $pass_
    }

    elseif ($sid_) {
        $link_ = $link_ + "?sid=" + $sid_
    }

    try {
        $res_ = Invoke-WebRequest -Uri $link_

        #удаляю комментарии из ответа
        $content_ = $res_.Content.ToString();
    
        $startComment_ = $content_.IndexOf("/*");

        if ($startComment_ -ne -1) {
            $content_ = $content_.Remove($startComment_);
        }
   
        $json_ = ConvertFrom-Json -InputObject $content_

        return $json_
    }
    catch {
        Write-Host "Невозможно получить JSON объект по ссылке: $uri_"
    }
}

#получение GUID сервера
#uri_ - ссылка для доступа к серверу
#usr_ - пользователь для досутпа к серверу
#pass_ - пароль пользователя
function GetServerGuid {
    param(
        $uri_, 
        $usr_, 
        $pass_
    )
    #login для получения SID на сервере
    $jsonLogin = GetJSONfromTrassir -uri_ "$uri_/login/" -usr_ $usr_ -pass_ $pass_

    #объект настроек сервера
    $srvSet_ = GetJSONfromTrassir -uri "$uri_/settings/" -sid_ $jsonLogin.sid
    return $srvSet_.name
}

#получение GUID  цепочки серверов по URI
#Возвращает хеш-таблицу с GUID и URI
#uri_ - ссылка для доступа к серверу
#usr_ - пользователь для досутпа к серверу
#pass_ - пароль пользователя
#sid_ - идентификатор сессии
function GetServersGuids {
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $uri_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $sid_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $usr_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $pass_
    ) 
    #хеш-таблица GUID серверов и URI к ним
    $srvGuids = [ordered]@{}

    #добавляю GUID текущего сервера
    $srvGuid = GetServerGuid -uri_ $uri_ -usr_ $usr_ -pass_ $pass_

    if ($srvGuid) {
        $srvGuids.Add($srvGuid, $uri_)
    }
  
    #получаю подключенные по сети серверы к текущему по рекурсии
    $netSrvs = GetJSONfromTrassir -uri "$uri_/settings/network/" -sid_ $sid_

    #перебираю сервервы подключенные по сети
    foreach ($netSrv in $netSrvs.subdirs) {
        #получаю IP-адрес каждого сервера       
        $srvIp = GetJSONfromTrassir -uri "$uri_/settings/network/$netSrv/ip_address" -sid_ $sid_
        #если у сервера есть IP адрес
        if ($srvIp.value) {
            #получаю URI сетевого сервера
            $netSrvURI = "https://" + $srvIp.value + ":8080"

            #добавляю его в массив GUID
            $srvGuid = GetServerGuid -uri_ $netSrvURI -usr_ $usr_ $pass_
            if ($srvGuid) {               
                $srvGuids.Add($srvGuid, $netSrvURI)
            }    
        }    
    }
    return $srvGuids
}

#запись прав на камеры в сервер
#userID_ - ID пользователя на сервере
#acl_ - строка с правами доступа
#uri_ - ссылка для доступа к серверу
#sid_ - идентификатор сессии
function WriteACLtoTrassir {
    param(
        $userID_, 
        $acl_, 
        $uri_, 
        $sid_
    )
    Write-Host "Запись прав на сервер по UserID $userID_ $uri_"
    $srvURI = $uri_ + "/settings/users/" + $userID_ + "/?sid=" + $sid_

    #параметр ACL, передающийся в теле запроса
    $bodyACL = "acl=" + $acl_

    #POST запрос на установку базовых прав (экспорт архива, экспорт архива без размытия)
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "base_rights=8448"

    #POST запрос на установку прав локального подключения
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "enable_local=0"

    #POST запрос на установку прав кнопки настройки
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "settings_button=0"

    #POST запрос на установку прав кнопки выключения
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "shutdown_button=0"  

    #POST запрос на установку прав пользователю
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body $bodyACL

    Write-Host "ACL: $bodyACL"
}

#обновление прав пользователей на регистраторах
#принимает 
#$excludedUsers_ - массив с пользователями исключениями
#$uri_ - ссылка на регистратор
#$srvGuids_ - массив GUID серверов
#$sid_ - идентификатор сессии
#
#$ADserver_ - Сервер AD
function UpdateUsersACL {
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $excludedUsers_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $uri_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $srvGuids_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $sid_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $userAllowedChannels_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $usersWithAdditionalRights_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $userAllowedModules_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $ADserver_
    )
    Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Выбран сервер $uri_"

    #получение настроек пользователей на сервере
    $jsonUsers = GetJSONfromTrassir -uri_ "$uri_/settings/users/" -sid_ $sid_

    #перебираю ID пользователей в ответе сервера
    foreach ($userID in $jsonUsers.subdirs) {          
        #получаю настройки каждого пользователя из списка
        $jsonUser = GetJSONfromTrassir -uri_ "$uri_/settings/users/$userID/name" -sid_ $sid_

        #если пользователь не входит в список исключений
        if ($jsonUser.value -and !$excludedUsers_.Contains($jsonUser.value)) {
            #права пользователя
            $acl = $null
            
            #перебираю серверные GUID
            foreach ($srvGuid in $srvGuids_.Keys) {     

                #получаю права пользователя по текущему GUID сервера    
                $getAcl = GetUsersAcl -srvGUID_ $srvGUID -userName_ $jsonUser.value -userAllowedChannels_ $userAllowedChannels_ -usersWithAdditionalRights_ $usersWithAdditionalRights_ -userAllowedModules_ $userAllowedModules_ 

                #если права пользователя не пустые
                if ($getAcl) {  
                    #формирую права из прав на сервер и на группы из АД
                    $acl = $acl + $getAcl + ","
                }
                else {
                    Write-Warning -Message "$((Get-Date).toString("yyyy/MM/dd HH:mm:ss")) Ошибка получения прав пользователя! У $($jsonUser.value) нет прав на сервере $srvGuid $($srvGuids_[$srvGuid])"
                }
            }

            #если права создались не пустые
            if ($acl) {
                #обрезание ещё никому не мешало
                $acl = $acl.TrimEnd(",") 

                #Имя пользователя на сервере и права
                Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Пользователю $($jsonUser.value) назначены права"

                #пишу права по ID пользователя в текущий сервер
                WriteACLtoTrassir -userID_ $userID -acl_ $acl -uri_ $uri_ -sid_ $sid_
            }
            else {
                #Имя пользователя на сервере и права
                Write-Warning -Message "$((Get-Date).toString("yyyy/MM/dd HH:mm:ss")) Пользователю $($jsonUser.value) записаны пустые права"
                #пишу пустые права по ID пользователя в текущий сервер
                WriteACLtoTrassir -userID_ $userID -acl_ $acl -uri_ $uri_ -sid_ $sid_
            }
        }    
    }
}

#создание групп в AD по имени канала в Trassir
function CreateGroupsByChannels {
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $srvUri_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $sdkPass_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $OUsrv_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $OUmod_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $ADserver_
    )

    #получаю JSON-объект обьектов сервера Trassir
    $trObj = GetJSONfromTrassir -uri_ "$srvUri_/objects/" -sdkPass $sdkPass_

    #cписок серверов из объектов
    $serversFromObj = $trObj | Where-Object { $_.class -eq "Server" }

    #пребираю список серверов и создаю OU
    foreach ($server in $serversFromObj) { 
        #строка с OU для текущего сервера
        $strOU = "OU=" + $server.name + "," + $OUsrv_

        #проверка наличия OU по имени
        $issetOUbyName = Get-ADOrganizationalUnit -Server $ADserver_ -SearchBase $OUsrv_ -Filter { DistinguishedName -eq $strOU }

        $serverGuid = $server.guid

        ################
        #OU для каналов#
        ################

        #проверка наличия OU по описанию
        $issetOUbyDescr = Get-ADOrganizationalUnit -Server $ADserver_ -SearchBase $OUsrv_ -Filter { Description -eq $serverGuid } 

        #если не создан OU с таким описанием и если не создан OU с таким именем
        if (!$issetOUbyDescr -and !$issetOUbyName) {
            try {
                #создаю OU по имени сервера с описанием
                New-ADOrganizationalUnit -Server $ADserver_ -Name $server.name -Path $OUsrv_ -Description $serverGuid -PassThru | Out-Null
                Write-Host "Создан OU $($server.name) с описанием $serverGuid"
            }
            catch {
                Write-Host "Невозможно создать OU $($server.name)  с описанием $serverGuid"
                $PSItem.Exception
                Write-Host ""
            }
            
        }
        #если создан OU с таким описанием и другим именем
        if ($issetOUbyDescr -and !$issetOUbyName) {
            try {
                #переименовываю OU исходя из нового названия сервера
                Rename-ADObject -Server $ADserver_ -Identity $issetOUbyDescr.ObjectGUID -NewName $server.name 
            }
            catch {
                Write-Host "Невозможно переименовать OU $($server.name) с описанием $serverGuid"
                $PSItem.Exception
                Write-Host ""
            }
        }


        #каналы из объектов
        $channelsFromObj = $trObj | where-object { $_.class -eq "Channel" }

        #пербираю каналы из объектов
        foreach ($channel in $channelsFromObj) {
            $parent = $channel.parent.TrimEnd("C")
            $guid = $channel.guid

            #получаю сервер по имени канала
            $serverCh = $serversFromObj | Where-Object { $_.guid -eq $parent }

            #формирую путь к обекту канала из GUID родителя и GUID канала
            $objPath = "/" + $parent + "/channels/" + $guid 
    
            #формирую путь к OU для создания группы
            $OUpath = "OU=" + $serverCh.name + "," + $OUsrv_

            #имя канала
            $chName = $channel.name

            #проверка наличия грппы по имени
            $issetGroupByName = Get-ADGroup -Server $ADserver_ -SearchBase $OUsrv_ -Filter { Name -eq $chName } 

            #проверка наличия группы по описанию
            $issetGroupByDescr = Get-ADGroup -Server $ADserver_ -SearchBase $OUsrv_ -Filter { Description -eq $objPath }

    
            #если нет группы с таким описанием и нет группы с таким именем
            if (!$issetGroupByDescr -and !$issetGroupByName) {     
                try {
                    #создаю группу с именеи и объектом канала в описании 
                    New-ADGroup -Server $ADserver_ $channel.name -Path "$OUpath" -GroupScope DomainLocal -GroupCategory Distribution -Description $objPath 
                    Write-Host "Создана группа: $($channel.name) c ID канала $objPath"
                }
                catch {
                    Write-Host "Невозможно создать группу: $($channel.name)"
                    $PSItem.Exception
                    Write-Host ""        
                }              
            }

            #если есть группа с таким описанием, но не c именем
            if ($issetGroupByDescr -and !$issetGroupByName) { 

                try {
                    Write-Host "Переименование группы: $($issetGroupByDescr.name) -> $($channel.name)"
                    #переименовываю группу исходя из нового названия канала
                    Rename-ADObject -Server $ADserver_ -Identity $issetGroupByDescr.ObjectGUID -NewName $channel.name 
                    #ну и SamAccountName тоже нужно поменять
                    Set-ADGroup -Server $ADserver_ -Identity $issetGroupByDescr.ObjectGUID -SamAccountName $channel.name
                }
                catch {
                    Write-Host "Невозможно переименовать группу: $chName -> $($channel.name) $objPath"
                    $PSItem.Exception
                    Write-Host ""
                }
            }       

        }

        ################
        #OU для модулей#
        ################

        #строка с OU для текущего сервера
        $strOU = "OU=" + $server.name + "," + $OUmod_
    
        #проверка наличия OU по имени
        $issetOUbyName = Get-ADOrganizationalUnit -Server $ADserver_ -SearchBase $OUmod_ -Filter { DistinguishedName -eq $strOU }

        #проверка наличия OU по описанию
        $issetOUbyDescr = Get-ADOrganizationalUnit -Server $ADserver_ -SearchBase $OUmod_ -Filter { Description -eq $serverGuid } 

        #если не создан OU с таким описанием
        if (!$issetOUbyDescr) {
            #если не создан OU с таким именем
            if (!$issetOUbyName) {
                try {
                    #создаю OU по имени сервера с описанием
                    New-ADOrganizationalUnit -Server $ADserver_ -Name $server.name -Path $OUmod_ -Description $serverGuid -PassThru | Out-Null
                    Write-Host "Создан OU $($server.name) с описанием $serverGuid"
                }
                catch {
                    Write-Host "Невозможно создать OU $($server.name)  с описанием $serverGuid"
                    $PSItem.Exception
                    Write-Host ""
                }
            }
        }
        else {
            try {
                #переименовываю OU исходя из нового названия сервера
                Rename-ADObject -Server $ADserver_ -Identity $issetOUbyDescr.ObjectGUID -NewName $server.name 
            }
            catch {
                Write-Host "Невозможно переименовать OU $($server.name) с описанием $serverGuid"
                $PSItem.Exception
                Write-Host ""
            }
        }

        #получаю JSON-объект карт сервера Trassir
        $trMaps = GetJSONfromTrassir -uri_ "$srvUri_/settings/map/" -sdkPass $sdkPass_

        #cписок Guid карт
        $mapsGuids = $trMaps.subdirs

        #перебираю GUID и обращаюсь к каждой карте
        foreach ($mapGuid in $mapsGuids) {
            $mapName = GetJSONfromTrassir -uri_ "$srvUri_/settings/map/$mapGuid/name" -sdkPass $sdkPass_

        }
        # Write-Host $mapsFromtrMaps

    }


}

#запись прав на камеры в сервер
#userID_ - ID пользователя на сервере
#acl_ - строка с правами доступа
#uri_ - ссылка для доступа к серверу
#sid_ - идентификатор сессии
function WriteACLtoTrassir {
    param(
        $userID_, 
        $acl_, 
        $uri_, 
        $sid_
    ) 
    Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Запись прав на сервер по UserID $userID_ $uri_"
    $srvURI = $uri_ + "/settings/users/" + $userID_ + "/?sid=" + $sid_

    #параметр ACL, передающийся в теле запроса
    $bodyACL = "acl=" + $acl_

    #POST запрос на установку базовых прав
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "base_rights=256"

    #POST запрос на установку прав локального подключения
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "enable_local=0"

    #POST запрос на установку прав кнопки настройки
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "settings_button=0"

    #POST запрос на установку прав кнопки выключения
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body "shutdown_button=0"

    #POST запрос на установку прав пользователю
    $res = Invoke-WebRequest -Method 'Post' -Uri $srvURI -ContentType 'application/x-www-form-urlencoded' -Body $bodyACL

    Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") $bodyACL
    Write-Host " "
}

#Создание пользователя на сервере
#UsName_ - имя нового пользователя
#UsPass_ - пароль нового пользователя
#acl_ - строка с правами доступа
#sid_ - идентификатор сессии
function CreateUser {
    param(
        $UsName_, 
        $UsPass_, 
        $acl_, 
        $uri_, 
        $sid_
    )
    Write-Host " "
    Write-Host "Создание пользователя $UsName_ / $UsPass_ URI $uri_"
    #получаю ID следующего пользователя, который будет создан
    $newUserID = GetJSONfromTrassir -uri_ "$uri_/settings/users/user_add/new_user_id" -sid_ $sid_

    #задаём имя пользователя
    $newName = GetJSONfromTrassir -uri_ "$uri_/settings/users/user_add/new_user_name=$UsName_" -sid_ $sid_
    #если вернулось 1
    if ($newName.success -eq "1") {
        #задаём пароль
        $newPass = GetJSONfromTrassir -uri_ "$uri_/settings/users/user_add/new_user_password=$UsPass_" -sid_ $sid_
        #если вернулось 1
        if ($newPass.success -eq "1") {
            #создаём учётную запись
            $createNow = GetJSONfromTrassir -uri_ "$uri_/settings/users/user_add/create_now=1" -sid_ $sid_

            #если вернулось 1
            if ($createNow.success -eq "1") {
                #пишу ACL в сервер
                WriteACLtoTrassir -userID_ $newUserID.value -acl_ $acl_ -uri_ $uri_ -sid_ $sid_            
            }
            else {
                Write-Host "Не удалось создать учётную запись "
            }
        }
        else {
            Write-Host "Не удалось задать пароль пользователя " 
        }
    }
    else {
        Write-Host "Не удалось задать имя пользователя "
        Write-Host $newName 
    }
}

function SendEmail {
    param(
        $subject_, 
        $to_, 
        $body_
    )

    $from = "trassir@pr-lg.ru"
    $SMTPServer = "smtp.pr-lg.ru"
    $login = 'trassir@pr-lg.ru'

    # Конвертируем пароль в защищенную строку
    $password = 'q5FqV4k7Us' | ConvertTo-SecureString -AsPlainText -Force
    # Создаем единый объект с логином и паролем
    $cred = New-Object system.Management.Automation.PSCredential($login, $password)

    Send-MailMessage -SmtpServer $SMTPServer -Port 25 -Credential $cred -To $to_ -From $from -Body $body_ -Subject $subject_ -Encoding utf8
}

#####################################################
#Получает список пользователей с доп. правами на каналы из AD
#####################################################
# Возвращает хеш-таблицу с именами сотрудников и правами в
######################################################
#$OUserversGroups_ - путь к OU с группами камер
#$OUchannelsRightsGroups_ - путь к OU с группами дополнительного доступа
#$ADserver_ - Сервер AD
function GetTrassirUsersFromAD {
    param (
        $OUserversGroups_,
        $OUchannelsRightsGroups_,
        $ADserver_
    )
    Write-Host "Получение списка пользователей с сервера AD $ADserver_, которые имеют доступ в Trassir"
    Write-Host "Доступ предоставлен через группы в OU $OUserversGroups_"
    #хеш-таблица пользователей и их прав
    $usersRights = @{}

    #все пользователи камер
    #получаю все группы в OU с группами каналов камер, выбираю всех членов с object-class user, выбираю уникальных SamAccountname  
    $users = Get-ADGroup -SearchBase $OUserversGroups_ -Filter * -Server $ADserver_ | Get-ADGroupMember -Server $ADserver_ | Where-Object { $_.objectClass -eq "user" } | Select-Object SamAccountName -unique

    #добавляю в таблицу пользователей с базовыми правами 3
    #исходные права на каждый канал включают в себя: Просмотр 1, Архив 2
    foreach ($u in $users) { 
        $usersRights.Add($u.sAMAccountName, "3")
    }
    Write-Host "Получено $($users.count) пользователей"
    #пользователи с нестандартными правами
    #получаю все группы в OU с группами дополнительных прав, выбираю всех членов с object-class user, выбираю уникальных SamAccountname  
    $users = Get-ADGroup -SearchBase $OUchannelsRightsGroups_ -Filter * -Server $ADserver_ | Get-ADGroupMember -Server $ADserver_ | Where-Object { $_.objectClass -eq "user" } | Select-Object SamAccountName -unique

    foreach ($u in $users) {
        #если есть пользователь с изменёнными правами в списке всех пользователей
        if ($usersRights.ContainsKey($u.SamAccountName)) {
            #получаю описание групп пользователя из OU с дополнительными правами
            $descrGr = Get-ADPrincipalGroupMembership $u.SamAccountName -Server $ADserver_ | Where-Object { $_.distinguishedName -match $OUchannelsRightsGroups_ } | Get-ADGroup -Properties description -Server $ADserver_ | Select-Object Description

            #$descrGr = Get-ADUser $u.SamAccountName -Server $ADserver_ -Properties MemberOf | Select-Object MemberOf -ExpandProperty MemberOf | Get-ADGroup -Server $ADserver_ -Properties Description | Select-Object Description

            $rights = 3
            #перебираю права, суммирую с базовыми
            foreach ($right in $descrGr) {
                $rights = $rights + [int]$right.Description;
            }
            #меняю права у пользователя
            $usersRights[$u.sAMAccountName] = $rights
        }

    }

    Write-Host "из которых $($users.count) c изменёнными дополнительными правами."

    return $usersRights
}

#####################################################
#Проверка  и сравнение пользователя сервера Trassir
#####################################################
# Обновляет права из AD если сотрудник, есть на сервере
# Создаёт учётку и назначает права из AD если у сотрудника есть прва на сервере. Отправляет письмо с инструкцией
# Возвращает хеш-таблицу с именами и паролями сотрудников, котоыре были созданы за время раоты скрипта
######################################################
#chkUserName_ - имя пользователя для проверки
#newUsers_ - хеш-таблица пользователей которые были созданы во время работы этого скрипта
#uri_ - ссылка на основной сервер
#srvGuids_ - массив с GUID серверов
#$OUserversGroups_ - путь к OU с группами камер
#$OUchannelsRightsGroups_ - путь к OU с группами дополнительного доступа
#sid_ - SID идентфифкатор сессии
#$ADserver_ - Сервер AD
function CheckUserOnServer {
    param
    (      
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $userAllowedChannels_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $usersWithAdditionalRights_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $userAllowedModules_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $chkUserName_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [hashtable]
        $newUsers_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [array] 
        $exUsers_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $uri_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [array] 
        $srvGuids_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $sid_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $ADserver_
    )
        
    Write-Host " "
    Write-Host "Проверка и сравнение пользователей на сервере $uri_"
    
    #cписок пользователей и паролей созданных за время работы скрипта
    $nUsers = @{}
    $nUsers = $newUsers_

    #получение настроек пользователей на сервере
    $jsonUsers_ = GetJSONfromTrassir -uri_ "$uri_/settings/users/" -sid_ $sid_

    #хеш-таблица пользователи на сервере с ID
    $srvUsers = @{}
    #перебираю ID пользователей в ответе сервера, заполняю массив $srvUsers
    foreach ($userID in $jsonUsers_.subdirs) {          
        #получаю настройки каждого пользователя из списка
        $jsonUser = GetJSONfromTrassir -uri_ "$uri_/settings/users/$userID/name" -sid_ $sid_  

        #если пользователь не входит в список исключений
        if ($jsonUser.value -and !$exUsers_.Contains($jsonUser.value)) {           
            #формирую массив пользователей c их ID 
            $srvUsers.Add($jsonUser.value, $userID)
        }
    }

    #Eсли пользователь есть на сервере - меняю ему права
    if ($srvUsers.Contains($chkUserName_)) {
        Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Пользователь $chkUserName_ ID $($srvUsers[$chkUserName_]) есть на сервере $uri_"

        $acl = ""
        #перебираю GUID серверов и запрашиваю ACL пользователя по каждому из них
        foreach ($srvGUID in $srvGuids_.Keys) {
            $a = GetUsersAcl -srvGUID_ $srvGUID -userName_ $chkUserName_ -userAllowedChannels_ $userAllowedChannels_ -usersWithAdditionalRights_ $usersWithAdditionalRights_ -userAllowedModules_ $userAllowedModules_ 

            #формирую строку с правами
            $acl = $acl + $a + ","
        }
        $acl = $acl.TrimEnd(",").TrimStart(",")

        #пишу права на сервер 
        WriteACLtoTrassir -userID_ $srvUsers[$chkUserName_] -acl_ $acl -uri_ $uri_ -sid_ $sid_
    }

    #если пользователя нет на сервере 
    else {
        Write-Host (Get-Date).toString("yyyy/MM/dd HH:mm:ss") "Пользователя $chkUserName_ нет на сервере $uri_"
                        
        $acl = ""
        #перебираю GUID серверов и запрашиваю ACL пользователя по каждому из них
        foreach ($srvGUID in $srvGuids_.Keys) {
            $a = GetUsersAcl -srvGUID_ $srvGUID -userName_ $chkUserName_ -userAllowedChannels_ $userAllowedChannels_ -usersWithAdditionalRights_ $usersWithAdditionalRights_ -userAllowedModules_ $userAllowedModules_ 

            #формирую строку с правами
            $acl = $acl + $a + ","
        }
        $acl = $acl.TrimEnd(",").TrimStart(",")

        #если права не пустые
        if ($acl -ne "") {  
            #если пользователь за время работы скрипта не создавался
            if (!$nUsers.ContainsKey($chkUserName_)) {
                #генерирую ему пароль
                $pass = Get-Random -count 9 -input (48..57 + 65..90 + 97..122) | ForEach-Object -begin { $p = $null } -process { $p += [char]$_ } -end { $p }
                #добавляю в список созданных пользователей
                $nUsers.Add($chkUserName_, $pass)
            }
            else {
                $pass = $nUsers[$chkUserName_]
            }

            #создаю пользователя
            CreateUser -UsName $chkUserName_ -UsPass $pass -acl_ $acl -uri_ $uri_ -sid_ $sid_
            
            #получаю объект пользователя из AD с свойством mail
            $usrAD = Get-ADUser $chkUserName_ -Property mail

            #если у пользователя в AD есть поле e-mail
            if ($usrAD.mail) {              
                $regName = $uri_.TrimEnd(":8080").TrimStart("https://")

                $linkPC = "https://profitleague.kdb24.ru/article/136688/"
                $linkMob = "https://profitleague.kdb24.ru/article/144261/"

                $body = "
                Здравствуйте.

                Адрес регистратора: " + $regName + "
                Уровень рекурсии: 2
                Имя пользователя: " + $chkUserName_ + "
                Пароль: " + $pass + "

                Инструкция по настройке подключения на ПК: " + $linkPC + "
                Инструкция по настройке мобильного клиента: " + $linkMob + "

                С уважением,
                Робот"

                $subject = "Создана учётная запись на видеорегистратор " + $regName
                
                #отправляем ему письмо
                SendEmail -subject_ $subject -to_ $usrAD.mail -body_ $body
            }
        }

    }
    return $nUsers
}

######################################
##
##
## NEW NEW NEW NEW NEW NEW NEW NEW NEW NEW NEW NEW NEW NEW NEW 
##
##
###################################################
#Получение всех пользователей с правами из AD
#####################################################
# Получает все группы в которых есть права у пользователей
#Получает всех пользователей AD 
#Собирает в хеш-таблицу с именами пользоватлей и каналами к которым есть доступ
######################################################
#$OUserversGroups_ - путь к OU с группами камер
#$OUusers_ - путь к OU с пользователями
#$ADserver_ - Сервер AD
function GetAllUsersWithAllowedChannels {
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

    ###############################################################################################################################################################

    #запрос всех групп с доступом к каналам камер в Trassir
    $trassirChannelsGroups = Get-ADGroup -Server $ADserver_ -Filter * -SearchBase $OUserversGroups_ -Properties name, DistinguishedName, description, member

    #хеш-таблица со всеми группами и их описанием
    #ключ - название группы, значение - список с описанием группы или её "подгрупп"
    $groupDescription = @{}

    #перебираю группы, заполняю хеш таблицу описанием с ChannelID
    foreach ($group in $trassirChannelsGroups) {
        if ($group.Description) {
            #cписок с ID каналов камер у каждой группы
            $channelsID = New-Object 'System.Collections.Generic.List[System.Object]'
            #добавляю описание группы к списку ID каналов
            $channelsID.Add($group.Description)

            #добавляю в хеш таблицу Имя группы и cписок с ID каналов камер
            $groupDescription.Add($group.Distinguishedname, $channelsID)
        }
    }

    #перебираю группы, заполняю хеш таблицу описанием с ChannelID
    foreach ($group in $trassirChannelsGroups) {
        #если описание у группы пустое, предполагаю что эта группа является членом групп камер
        if (!$group.Description) {
            $channelsID = New-Object 'System.Collections.Generic.List[System.Object]'

            #получаю группы каналов камер
            $subGroups = Get-ADGroup -Server $ADserver_ $group.Distinguishedname -Properties memberOf
        
            #перебираю группы каналов камер, добавляю ID полученные выше
            foreach ($member in $subGroups.MemberOf) {
                try {
                    $channelsID.Add($groupDescription[$member][0]) 
                }
                catch {
                    Write-Warning -Message "$member $($groupDescription[$member])"
                }
                    
            }
            #добавляю в хеш таблицу Имя группы и cписок с ID каналов камер
            $groupDescription.Add($group.Distinguishedname, $channelsID)
        } 
    }

    ################################################################################################################################################################

    $allUsers = Get-ADUser  -Server $ADserver_ -Filter *  -SearchBase $OUusers_ -Properties name, DistinguishedName, description, memberOf

    #хеш таблица с правами пользователей
    # ключ - имя пользователя, значение - сортированный список ID каналов камер
    $userAllowedChannels = @{}

    #перебираю всех пользователей
    foreach ($user in $allUsers) {
        $allowedChannels = New-Object 'System.Collections.Generic.List[System.Object]'

        #перебираю группы пользователя
        foreach ($userGroup in $user.MemberOf) {
            #сравниваю группы пользователей с группами из списка
            if ($trassirChannelsGroups.Distinguishedname -contains $userGroup) { 
                #добавляю каналы камер к существующим
                $allowedChannels = $allowedChannels + $groupDescription[$userGroup];
            }
        }
        #если список каналов получился не пустым
        if ($allowedChannels) {
            #сортирую и оставляю уникальные значения
            $allowedChannels = $allowedChannels | Sort-Object -Unique
            #добавляю список каналов к хеш таблице
            $userAllowedChannels.Add($user.SamAccountName, $allowedChannels)
        }
    }

    return $userAllowedChannels

}

###################################################
#Получение всех пользователей AD
#####################################################
# Получает все группы в которых есть права у пользователей
#Получает всех пользователей AD 
#Собирает список с именами пользоватлей
######################################################
#$OUserversGroups_ - путь к OU с группами камер
#$OUusers_ - путь к OU с пользователями
#$ADserver_ - Сервер AD
function GetAllUsers {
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

    #все пользователи домена
    $allUsers = Get-ADUser  -Server $ADserver_ -Filter *  -SearchBase $OUusers_ -Properties sAMAccountName, memberOf

    #запрос всех групп с доступом к каналам камер в Trassir
    $trassirChannelsGroups = Get-ADGroup -Server $ADserver_ -Filter * -SearchBase $OUserversGroups_ -Properties name, DistinguishedName, description, member

    #список с именами пользователей
    $users_tr = New-Object 'System.Collections.Generic.List[System.Object]'

    #перебираю всех пользователей
    foreach ($user in $allUsers) {
        #перебираю группы пользователя
        foreach ($userGroup in $user.MemberOf) {
            #сравниваю группы пользователей с группами из списка
            if ($trassirChannelsGroups.Distinguishedname -contains $userGroup) { 
                #добавляю пользователя в список
                if (!$users_tr.Contains($user.sAMAccountName)) {
                    $users_tr.Add($user.sAMAccountName)
                }
            }
        }
    }
    return $users_tr
}



###################################################
#Получение всех пользователей с дополнительными правами на каналы из AD
#####################################################
# Получает все группы в которых есть дополнительные права на каналы пользователей
# Получает всех пользователей AD 
# Собирает в хеш-таблицу с именами пользоватлей и дополнительными правами пользователей
######################################################
#$OUchannelRightsGroup_ - путь к OU с дополнительными правами пользователей
#$OUusers_ - путь к OU с пользователями
#$ADserver_ - Сервер AD
function GetAllUsersWithAdditionalRights {
    param
    (            
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $OUchannelRightsGroup_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $OUusers_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] 
        $ADserver_
    )

    #пользователи с дополнительными правами на каналы
    $usersWithAdditionalRights = @{}

    #заправшиваю все группы с дополнительными правами на каналы
    $trassirChannelsRightsGroups = Get-ADGroup -Server $ADserver_ -Filter * -SearchBase $OUchannelRightsGroup_ -Properties name, DistinguishedName, description, member

    #хеш-таблица прав на каналы
    #ключ - название группы, значение описание группы
    $channelsRights = @{}

    #перебираю группы с дополнительными правами
    foreach ($group in $trassirChannelsRightsGroups) {    
        if ($group.Description) {
            $channelsRights.Add($group.DistinguishedName, $group.Description)
        }
    }

    #запрашиваю всех пользователей AD
    $allUsers = Get-ADUser  -Server $ADserver_ -Filter *  -SearchBase $OUusers_ -Properties name, DistinguishedName, description, memberOf

    #перебираю всех пользователей
    foreach ($user in $allUsers) {
        #переменная дополнительных прав на каналы
        $additionalRights = 0

        #перебираю группы пользователя
        foreach ($userGroup in $user.MemberOf) {
            #сравниваю группы из списка с группами пользователя
            if ($trassirChannelsRightsGroups.Distinguishedname -contains $userGroup) { 
                #добавляю права к существующим
                $additionalRights = $additionalRights + $channelsRights[$userGroup];
            }
        }

        #если права получились не пустые
        if ($additionalRights) {
            #добавляю права к хеш таблице с дополнительными правами
            $usersWithAdditionalRights.Add($user.SamAccountName, $additionalRights)
        }
    }

    return $usersWithAdditionalRights
}

###################################################
#Формирует строку с правами на каналы, с доп правами. С правами на модули
#####################################################
# Получает хеш-таблицу с пользователями и правами, доп правами, правами на модули
# Получает ID сервера, Получает имя пользователя
# Собирает строку с правами пользователя на текущий сервер
######################################################
#$userAllowedChannels_ 
#$usersWithAdditionalRights_
#$userAllowedModules_
#$srvGUID_
#$userName_
#
function GetUsersAcl {
    param
    (    
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $userAllowedChannels_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $usersWithAdditionalRights_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        $userAllowedModules_,
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $srvGUID_, 
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]
        $userName_ 
    )

    ######################################################
    #Сформировать права по пользователю и регистратору

    #список разрешённых каналов
    $allowedChannels = New-Object 'System.Collections.Generic.List[System.Object]'

    #выбираем все разрешённые каналы для пользователя
    $allowedChannels = $userAllowedChannels_[$userName_];

    #права на каналы по-умолчанию
    $defaultChannelRights = 3

    #получаю дополнительные права пользователя на каналы
    $additionalUserRights = $usersWithAdditionalRights_[$userName_]

    #права на каналы = права по-умолчанию + доп. права
    $userChannelRights = $defaultChannelRights + $additionalUserRights
        
    #строка с правами
    $aclString = ""

    #если у пользователя есть права на каналы
    if ($allowedChannels) {

        foreach ($channel in $allowedChannels) {
            if ($channel.Contains($srvGUID_)) {
                $aclString = $aclString + $channel + "," + $userChannelRights + ","
            }
        }

        #выбираю все права на модули по пользователю
        $allowedModules = $userAllowedModules_[$userName_]

        foreach ($module in $allowedModules) {
            if ($module.Contains($srvGUID_)) {
                $aclString = $aclString + $module + ","
            }
        }

        $aclString = $aclString.Trim(",")
    }

    #если во время работы были получены права
    if ($aclString) {
        $aclString = "/" + $srvGUID_ + ",4410931412992," + $aclString
    }

    return $aclString
}
