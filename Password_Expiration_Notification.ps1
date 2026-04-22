<#
    Made by Arthur Chambost
    Password mail reminder for AD users
#>

Begin {
    if (-not(Get-Module ActiveDirectory)) {
        Import-Module -Name ActiveDirectory
    }
}

Process {
    # LOGGING FUNCTION
    $logFile = ".\Password_Expiration_Notification.log"   # <-- change path as needed

    function Write-Log {
        param([string]$Message)

        $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        Add-Content -Path $logFile -Value "$timestamp  $Message"
    }

    $from = "xxxxxx@xxxx.xx"
    $smtpServer = "xx.xx.xx.xx"
    $smtpPort = "xx"
    
    #  Get Domain Policy expiration
    $domain = Get-ADDefaultDomainPasswordPolicy
    $maxAge = $domain.MaxPasswordAge

    # Change here the password expration reminder limit
    # Reminder mail will be sent everyday after that
    $targetDate = (Get-Date).AddDays(5)

    $OUs = @(
    "OU=XXXXX,OU=XXXXX,DC=XXXXXXX,DC=XX")

$expiry_users = foreach ($ou in $OUs) { # Loop through each Organizational Unit stored in the $OUs array
    Get-ADUser -SearchBase $ou -Filter * -Properties GivenName, SamAccountName, Name, DisplayName, pwdLastSet, PasswordNeverExpires, mail, Enabled | # Retrieve all AD users from the current OU ($ou)
        
        # Filter the results to keep only users who:
        #   1. Do NOT have "PasswordNeverExpires" enabled
        #   2. Have a valid pwdLastSet value
        #   3. Have a password that will expire within the defined time window (computed as pwdLastSet + maxAge < targetDate)    
        Where-Object {
            -not $_.PasswordNeverExpires -and
            ($_.pwdLastSet -ne $null) -and
			$_.Enabled -eq $true -and
            (([datetime]::FromFileTime($_.pwdLastSet) + $maxAge).Date -lt $targetDate.Date) } | # Look for account who are going to expire with logic (pwdLastSet + maxAge < targetDate)

        # Select the filtered accounts and create two custom attributes
        Select-Object Name, GivenName, SamAccountName, DisplayName, mail,
            @{Name="ExpiryDate";Expression={([datetime]::FromFileTime($_.pwdLastSet) + $maxAge)}}, # Create custom attribute with Expiration Date calculated
            @{Name="DaysRemaining";Expression={([datetime]::FromFileTime($_.pwdLastSet) + $maxAge - (Get-Date)).Days}} # Create custom attribute with number of days before expiration
}

    foreach ($user in $expiry_users)
    {
        Write-Log "Mail sent to $($user.SamAccountName) - Expiration in $($user.DaysRemaining) Days"
        $to = $user.mail
        $subject = "Your password will expire in $($user.DaysRemaining) Days"

        $body = @"
            <style>
                p {
                    margin: auto;
                    width: 75%;
                    border: 1px solid red;
                    padding: 10px;        
                    border-width: thin;
                    font-family:'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
                }
            </style>
            <p style='background-color: red; text-align: center; color: white; font-size: large;'>
                <strong>Password Expiration Notice - $($user.DaysRemaining) Days Remaining</strong>
            </p>
            Hi $($user.GivenName),
            <br><br>
            You are receiving this email because your password for user account '<b>$($user.SamAccountName)</b>''
            will expire in <b>$($user.DaysRemaining)</b> days(s) on date <b>$($user.ExpiryDate)</b>. 
            <br>
            Please consider changing your password as soon as possible to avoid any logon problems.
            <br><br>

            <p><strong>To reset your user account password, please follow this quick guide:</strong></p>
            <ol>
            <li><strong>Press CTRL + ALT + DELETE</strong> on your keyboard.</li>
            <li>Select <strong>"Change a password"</strong> from the menu.</li>
            <li>Enter your <strong>current password</strong>.</li>
            <li>Type your <strong>new password</strong>, then confirm it by typing it again.</li>
            <li>Click <strong>Submit</strong> or press <strong>Enter</strong>.</li>
            <li>Use your new password the next time you log in.</li>
            </ol>
            <b>Please raise a request if you face any issue.</b>
            <br><br>
            Thank you,
            <br>
"@
        try
        {
            Send-MailMessage -From $From -to $to -Subject $Subject -Body $Body -BodyAsHtml -SmtpServer $SMTPServer -Port $SMTPPort -ErrorAction Stop #-UseSsl -Credential (Get-Credential) #-Attachments $Attachment <#-Cc $Cc#>
            Write-Host "$($user.Name): Email notification sent" -BackgroundColor DarkGreen
        }
        catch
        {
            Write-Host "$($user.Name): $Error" -BackgroundColor DarkRed
        }
    }
}
end{}