 try
	tell application "Finder"
		eject (every disk whose ejectable is true and local volume is true)
		display notification "Successfully ejected all external drives." with title "Ejector"
	end tell
on error errorMessage
	display notification "An error occurred: " & errorMessage with title "Ejector"
end try
