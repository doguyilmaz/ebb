package tree

import (
	"bytes"
	"testing"
)

func TestPartialChildCannotBePublishedEvenWhenTheRootLooksComplete(t *testing.T) {
	tree := New("/owned")
	tree.Write(func(w *Writer) { w.AddDir(tree.Root(), []byte("partial"), 0, FlagPartial) })
	var output bytes.Buffer
	if tree.Save(&output) == nil || output.Len() != 0 {
		t.Fatal("partial child was serialized as a complete disk snapshot")
	}
}
