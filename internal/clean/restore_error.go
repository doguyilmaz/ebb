package clean

import "fmt"

type RestoreReceiptError struct {
	Operation  Op
	PreviousID string
	Cause      error
}

func (e *RestoreReceiptError) Error() string {
	return fmt.Sprintf("restored %s, but could not save its restore receipt: %v", e.Operation.Path, e.Cause)
}
func (e *RestoreReceiptError) Unwrap() error         { return e.Cause }
func (e *RestoreReceiptError) RestoredOperation() Op { return e.Operation }
