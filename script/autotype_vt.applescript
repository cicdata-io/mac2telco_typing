use framework "AppKit"
use scripting additions
-- AutoType VT (Viettel): gõ clipboard bằng System Events keystroke
-- ============ CONFIG ============
property startDelay : 3 -- đếm ngược trước khi gõ (s)
property breatherEvery : 150 -- cứ N ký tự thì nghỉ dài 1 lần cho remote xả buffer
-- Các giá trị dưới được gán lại theo chế độ chọn lúc chạy
property chunkSize : 1 -- số ký tự mỗi lần bắn
property chunkDelay : 0.05 -- nghỉ giữa các lần bắn (s)
property lineDelay : 0.3 -- nghỉ sau Enter (s)
property shiftExtra : 0.04 -- nghỉ thêm sau ký tự cần Shift (s)
property breatherDelay : 0.6 -- thời gian nghỉ dài (s)
property typedCount : 0
property keystrokeCost : 0.017 -- thời gian 1 lệnh keystroke của System Events (đo thực tế, s)
property shiftChars : "~!@#$%^&*()_+{}|:\"<>?ABCDEFGHIJKLMNOPQRSTUVWXYZ"
-- DỪNG: bật Caps Lock, hoặc giữ Fn / 🌐
on run
	set typedCount to 0
	-- 1) Kiểm tra bộ gõ
	if not inputSourceOK() then return
	-- 2) Chọn tốc độ theo tình trạng mạng
	set profiles to speedProfiles()
	set idx to pickProfile(profiles)
	if idx = 0 then return
	-- Mỗi lệnh keystroke tốn ~17ms dù gõ bao nhiêu ký tự -> muốn nhanh phải bắn theo cụm lớn
	--            chunkSize chunkDelay lineDelay shiftExtra breather
	if idx = 1 then
		setProfile(24, 0, 0.01, 0, 0)
	else if idx = 2 then
		setProfile(8, 0.01, 0.025, 0, 0)
	else if idx = 3 then
		setProfile(3, 0.01, 0.06, 0, 0.2)
	else if idx = 4 then
		setProfile(1, 0.01, 0.25, 0.02, 0.5)
	else
		setProfile(1, 0.065, 0.6, 0.06, 1.0)
	end if
	-- 3) Đọc clipboard + ước tính thời gian
	set clipboardText to normalizeText(the clipboard as text)
	set textLines to paragraphs of clipboardText
	set lineCount to count of textLines
	set totalChars to count of clipboardText
	set estSec to (totalChars / chunkSize) * (chunkDelay + keystrokeCost) + totalChars * 0.002 + lineCount * (lineDelay + keystrokeCost) + (totalChars div breatherEvery) * breatherDelay
	set estSec to round estSec rounding up
	if not confirmStart(item idx of profiles, lineCount, totalChars, estSec, countUnsupported(clipboardText), "AutoType VT") then return
	set t0 to current date
	delay startDelay
	-- 4) Gõ (Enter chỉ bấm GIỮA các dòng -> giữ đúng xuống dòng như text gốc)
	repeat with i from 1 to lineCount
		if isAbortHeld() then
			beep
			display notification "Đã dừng tại dòng " & i & "/" & lineCount & " (Caps Lock / Fn)" with title "AutoType VT"
			return
		end if
		set thisLine to (item i of textLines) as string
		if thisLine is not "" then typeLine(thisLine)
		if i < lineCount then
			tell application "System Events" to key code 36 -- Enter
			delay lineDelay
		end if
	end repeat
	display notification "Hoàn tất " & lineCount & " dòng trong " & ((current date) - t0) & "s" with title "AutoType VT"
end run
on setProfile(cs, cd, ld, se, bd)
	set chunkSize to cs
	set chunkDelay to cd
	set lineDelay to ld
	set shiftExtra to se
	set breatherDelay to bd
end setProfile
-- Gõ 1 dòng: từng ký tự (chế độ chậm) hoặc theo cụm (chế độ nhanh)
on typeLine(theText)
	set theLen to count of theText
	set pos to 1
	repeat while pos ≤ theLen
		if isAbortHeld() then
			beep
			display notification "Đã dừng giữa dòng (Caps Lock / Fn)" with title "AutoType VT"
			error number -128
		end if
		set endPos to pos + chunkSize - 1
		if endPos > theLen then set endPos to theLen
		set chunk to text pos thru endPos of theText
		tell application "System Events" to keystroke chunk
		delay chunkDelay
		-- Ký tự cần Shift hay bị sai hoa/thường qua remote -> nghỉ thêm
		if chunkSize = 1 and shiftExtra > 0 then
			considering case
				if shiftChars contains chunk then delay shiftExtra
			end considering
		end if
		-- Nghỉ dài định kỳ để remote kịp xử lý buffer
		set typedCount to typedCount + (endPos - pos + 1)
		if typedCount ≥ breatherEvery then
			set typedCount to 0
			delay breatherDelay
		end if
		set pos to endPos + 1
	end repeat
end typeLine

-- ============ PHẦN CHUNG (giống hệt autotype_vnpt) ============
-- True nếu Caps Lock đang BẬT, hoặc đang giữ Fn / 🌐
on isAbortHeld()
	set f to (current application's NSEvent's modifierFlags()) as integer
	set capsOn to ((f div 65536) mod 2) = 1 -- NSEventModifierFlagCapsLock
	set fnHeld to ((f div 8388608) mod 2) = 1 -- NSEventModifierFlagFunction
	return capsOn or fnHeld
end isAbortHeld
on isCapsLockOn()
	set f to (current application's NSEvent's modifierFlags()) as integer
	return ((f div 65536) mod 2) = 1
end isCapsLockOn
on inputSourceOK()
	set currentInputSource to getInputSource()
	set okLayouts to {"com.apple.keylayout.ABC", "com.apple.keylayout.US", "ABC", "US", "U.S."}
	-- Không đọc được bộ gõ thì cho qua, tránh chặn nhầm
	if okLayouts contains currentInputSource or currentInputSource is "Không xác định" then return true
	-- Đang bật Tiếng Việt / bộ gõ khác: báo lỗi rồi thoát. Tắt Tiếng Việt xong bấm lại phím tắt.
	activate
	display dialog ¬
		"Đang bật bộ gõ [" & currentInputSource & "]." & return & return & ¬
		"Hãy TẮT Tiếng Việt (chuyển về ABC / U.S.) rồi bấm lại phím tắt." with title "Sai bộ gõ" buttons {"OK"} default button "OK" with icon stop
	return false
end inputSourceOK
on getInputSource()
	try
		set src to do shell script "defaults read com.apple.HIToolbox AppleSelectedInputSources | grep '\"Input Mode\"' | head -n 1 | awk -F'\"' '{print $4}'"
		if src is "" then
			set src to do shell script "defaults read com.apple.HIToolbox AppleSelectedInputSources | grep '\"KeyboardLayout Name\"' | head -n 1 | awk -F'=' '{print $2}' | tr -d ' ;\"'"
		end if
		if src is "" then set src to "Không xác định"
	on error
		set src to "Không xác định"
	end try
	return src
end getInputSource
-- 5 chế độ tốc độ, dùng chung cho VT và VNPT (giá trị cụ thể nằm ở setProfile của từng script)
on speedProfiles()
	return {"Siêu nhanh – ~400 ký tự/s (máy local, LAN)", "Nhanh – ~180 ký tự/s", "Vừa – ~90 ký tự/s", "Chậm – ~35 ký tự/s (mạng yếu)", "Rất chậm – ~12 ký tự/s (mạng rất lag)"}
end speedProfiles
-- Hộp chọn tốc độ, luôn chọn sẵn chế độ nhanh nhất (bấm Enter là chạy). Trả về index, 0 nếu Hủy.
on pickProfile(profiles)
	-- Mở qua phím tắt Shortcuts thì app không tự lên trước -> phải activate, không thì Enter không ăn
	activate
	set picked to choose from list profiles with title "Tốc độ gõ" with prompt "Mạng tới máy ảo đang thế nào?" default items {item 1 of profiles}
	if picked is false then return 0
	set picked to item 1 of picked
	repeat with i from 1 to count of profiles
		if item i of profiles is picked then return i
	end repeat
	return 0
end pickProfile
-- Hộp xác nhận + bắt tắt Caps Lock. Trả về false nếu Hủy.
on confirmStart(profileName, lineCount, totalChars, estSec, unsupported, appTitle)
	activate
	if totalChars = 0 then
		display dialog "Clipboard đang trống (hoặc không phải text)." with title appTitle buttons {"OK"} default button "OK" with icon stop
		return false
	end if
	set warn to ""
	if unsupported > 0 then set warn to return & "⚠️ " & unsupported & " ký tự ngoài bàn phím US (tiếng Việt có dấu, emoji…) có thể bị bỏ qua / sai." & return
	try
		display dialog ¬
			"Chế độ: " & profileName & return & ¬
			lineCount & " dòng, " & totalChars & " ký tự, ước tính ~" & estSec & "s." & return & warn & return & ¬
			"Bật CAPS LOCK (hoặc giữ Fn / 🌐) bất cứ lúc nào để DỪNG." & return & ¬
			"Nhấn 'Bắt đầu', bạn có " & startDelay & "s để click vào máy ảo." with title appTitle buttons {"Hủy", "Bắt đầu"} default button "Bắt đầu" cancel button "Hủy"
		-- Caps Lock đang bật thì script sẽ dừng ngay, nên bắt tắt trước
		repeat while isCapsLockOn()
			display dialog "Caps Lock đang BẬT." & return & "Hãy tắt Caps Lock rồi bấm 'Thử lại'." with title "Caps Lock" buttons {"Hủy", "Thử lại"} default button "Thử lại" cancel button "Hủy" with icon caution
		end repeat
	on error number -128
		return false
	end try
	return true
end confirmStart
-- Đổi ký tự "đẹp" hay gặp khi copy từ web/Word về ASCII: “ ” ‘ ’ – — … và NBSP
on normalizeText(t)
	set pairs to {{character id 8220, "\""}, {character id 8221, "\""}, {character id 8216, "'"}, {character id 8217, "'"}, {character id 8211, "-"}, {character id 8212, "-"}, {character id 8230, "..."}, {character id 160, " "}}
	set oldTID to AppleScript's text item delimiters
	repeat with p in pairs
		set AppleScript's text item delimiters to item 1 of p
		set parts to text items of t
		set AppleScript's text item delimiters to item 2 of p
		set t to parts as text
	end repeat
	set AppleScript's text item delimiters to oldTID
	return t
end normalizeText
-- Đếm ký tự không gõ được bằng bàn phím US (ngoài ASCII in được, tab, xuống dòng)
on countUnsupported(t)
	if t is "" then return 0
	set n to 0
	repeat with c in ((id of t) as list)
		set c to c as integer
		if c > 126 or (c < 32 and c is not in {9, 10, 13}) then set n to n + 1
	end repeat
	return n
end countUnsupported
