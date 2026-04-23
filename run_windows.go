//go:build windows

package main

import (
	"log"
	"os"

	"github.com/davidbyttow/govips/v2/vips"
)

func run() {
	vips.Startup(nil)
	defer vips.Shutdown()

	image, err := vips.NewImageFromFile("photo.jpg")
	if err != nil {
		log.Fatal(err)
	}

	// Scale to 50%
	if err := image.Resize(0.5, vips.KernelLanczos3); err != nil {
		log.Fatal(err)
	}

	buf, _, err := image.ExportJpeg(&vips.JpegExportParams{Quality: 85})
	if err != nil {
		log.Fatal(err)
	}
	os.WriteFile("resized.jpg", buf, 0644)
}
