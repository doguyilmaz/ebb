package clean

import (
	"bytes"
	"context"
	"os"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
)

type openFile struct{ path, command string }

// openFiles is one reading of the files this user's processes hold open. A
// reading that failed or timed out is empty: it can show a folder is in use,
// never that it is not.
type openFiles struct {
	read  bool
	files []openFile
}

func (o *openFiles) userOf(ctx context.Context, env sys.Env, folders ...string) (command string, used bool) {
	if !o.read {
		o.read = true
		ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
		defer cancel()
		out, _ := env.Run(ctx, "", "/usr/sbin/lsof", "-w", "-n", "-P", "-F", "pcn")
		o.files = parseOpenFiles(out, os.Getpid())
	}
	for _, file := range o.files {
		if slices.ContainsFunc(folders, func(folder string) bool { return within(file.path, folder) }) {
			return file.command, true
		}
	}
	return "", false
}

func parseOpenFiles(out []byte, self int) []openFile {
	var files []openFile
	var command string
	skip := false
	for _, line := range bytes.Split(out, []byte{'\n'}) {
		if len(line) < 2 {
			continue
		}
		value := string(line[1:])
		switch line[0] {
		case 'p':
			pid, err := strconv.Atoi(value)
			skip, command = err != nil || pid == self, ""
		case 'c':
			command = lsofText(value)
		case 'n':
			if path := lsofText(value); !skip && strings.HasPrefix(path, "/") {
				files = append(files, openFile{path: path, command: command})
			}
		}
	}
	return files
}

// lsof writes a backslash as \\ and every byte outside printable ASCII as \xNN.
func lsofText(text string) string {
	if !strings.ContainsRune(text, '\\') {
		return text
	}
	var decoded strings.Builder
	for i := 0; i < len(text); i++ {
		if text[i] == '\\' && i+3 < len(text) && text[i+1] == 'x' {
			if value, err := strconv.ParseUint(text[i+2:i+4], 16, 8); err == nil {
				decoded.WriteByte(byte(value))
				i += 3
				continue
			}
		}
		if text[i] == '\\' && i+1 < len(text) && text[i+1] == '\\' {
			i++
		}
		decoded.WriteByte(text[i])
	}
	return decoded.String()
}
