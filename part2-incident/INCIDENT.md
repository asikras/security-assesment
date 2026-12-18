* Note all the IPs involved.
* Take a note of production nat ip, and put explicit deny on IAM user policy except for this Production nat ip.
* Remove unwanted permission on compromised IAM user that used by production system
* Deactivate attacked created IAM user/keys
* Create least privilige IAM role needed for production vm.
* Delete/deactivate IAM user access key etc.
* Remove exposed secret from git history.
* Add github hook at repository level to check for plain text credentials with specific to pattern or file-name to be encrypted, it wont even allow developers to not to commit plain text locally.  