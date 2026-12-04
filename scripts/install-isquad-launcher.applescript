-- Source of the "Install iSquad" launcher app on Tyler's Mac.
-- Build it with: osacompile -o ~/Applications/"Install iSquad.app" scripts/install-isquad-launcher.applescript
-- Runs isquad in Terminal and closes the window if the install worked; on failure it stays open.
tell application "Terminal"
	activate
	set t to do script "~/.isquad/bin/isquad && exit"
	set w to window 1
	delay 3
	repeat 1800 times
		try
			if not (busy of t) then exit repeat
		on error
			exit repeat
		end try
		delay 1
	end repeat
	delay 1
	try
		if (count of processes of t) is 0 then close w
	end try
end tell
