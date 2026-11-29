class_name CsvLog
## The CSV logs in the user folder (balance, eye check, sharpness, depth): one line added
## per result. If the header has changed since the file was written (new columns added at
## the end), only the header line is replaced: the old rows are always kept.


static func append(path: String, header: String, line: String) -> void:
	var text := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	if not text.begins_with(header + "\n"):
		var nl := text.find("\n")
		text = header + "\n" + (text.substr(nl + 1) if nl >= 0 else "")
	text += line + "\n"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)
