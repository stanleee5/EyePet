// cc -O2 tools/overlays/eye_overlay.c $(libpng-config --cflags --ldflags) -o build/eye_overlay
// build/eye_overlay idle.png closed.png closed.overlay.png
// Same-sized sRGB PNGs. Only changed, opaque pixels can replace the base exactly.
#include <png.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void fail(const char *message) {
    fprintf(stderr, "%s\n", message);
    exit(1);
}

static unsigned char *read_rgba(const char *path, png_image *image) {
    image->version = PNG_IMAGE_VERSION;
    if (!png_image_begin_read_from_file(image, path)) fail(image->message);
    image->format = PNG_FORMAT_RGBA;
    unsigned char *pixels = malloc(PNG_IMAGE_SIZE(*image));
    if (!pixels) fail("Out of memory");
    if (!png_image_finish_read(image, NULL, pixels, 0, NULL)) fail(image->message);
    return pixels;
}

int main(int argc, char **argv) {
    if (argc != 4) fail("Usage: eye_overlay idle.png pose.png pose.overlay.png");
    png_image base = {0}, pose = {0}, check = {0};
    unsigned char *idle = read_rgba(argv[1], &base);
    unsigned char *target = read_rgba(argv[2], &pose);
    if (base.width != pose.width || base.height != pose.height) fail("Canvas sizes differ");
    size_t size = PNG_IMAGE_SIZE(pose);
    unsigned char *layer = calloc(1, size);
    if (!layer) fail("Out of memory");
    for (size_t i = 0; i < size; i += 4) {
        if (!memcmp(idle + i, target + i, 4)) continue;
        if (target[i + 3] != 255) fail("Changed pixel is translucent. Keep the full pose.");
        memcpy(layer + i, target + i, 4);
    }
    FILE *file = fopen(argv[3], "wbx");
    if (!file) fail("Provide a new output path");
    if (!png_image_write_to_stdio(&pose, file, 0, layer, 0, NULL)) fail(pose.message);
    if (fclose(file)) fail("Write failed");
    unsigned char *decoded = read_rgba(argv[3], &check);
    if (base.width != check.width || base.height != check.height) fail("Invalid overlay size");
    for (size_t i = 0; i < size; i += 4) {
        if (decoded[i + 3] == 255) memcpy(idle + i, decoded + i, 4);
        else if (decoded[i + 3] != 0) fail("Invalid overlay alpha");
    }
    if (memcmp(idle, target, size)) fail("Verification failed");
    free(decoded);
    free(layer);
    free(target);
    free(idle);
}
