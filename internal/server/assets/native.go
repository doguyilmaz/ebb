//go:build ebb_native

// Package assets omits the browser frontend from the Mac app's helper.
package assets

import "net/http"

const Native = true

func Handler(_ ...string) http.Handler { return http.NotFoundHandler() }
