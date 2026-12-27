#include "host/png.hpp"

#include <png.h>

#include <csetjmp>
#include <string>

namespace devilution::host {

namespace {

// libpng reports an error by jumping back to setjmp(), which skips destructors. So everything that owns memory is
// created by the caller, and the functions that call setjmp() only hold plain values.

void OnError(png_structp png, png_const_charp message)
{
	SetStreamError(std::string("PNG: ") + message);
	png_longjmp(png, 1);
}

void OnWarning(png_structp /*png*/, png_const_charp /*message*/)
{
}

void ReadData(png_structp png, png_bytep dst, png_size_t size)
{
	if (static_cast<Stream *>(png_get_io_ptr(png))->Read(dst, size, 1) != 1)
		png_error(png, "unexpected end of the file");
}

void WriteData(png_structp png, png_bytep src, png_size_t size)
{
	if (static_cast<Stream *>(png_get_io_ptr(png))->Write(src, size, 1) != 1)
		png_error(png, "the file cannot be written");
}

void FlushData(png_structp /*png*/)
{
}

bool Decode(png_structp png, png_infop info, Stream &in, std::vector<uint8_t> &rgba, std::vector<png_bytep> &rows, int &w, int &h)
{
	if (setjmp(png_jmpbuf(png)) != 0)
		return false;
	png_set_read_fn(png, &in, ReadData);
	png_read_info(png, info);
	png_set_strip_16(png);
	png_set_expand(png); // palette, 1/2/4-bit grey and tRNS
	png_set_gray_to_rgb(png);
	png_set_add_alpha(png, 0xFF, PNG_FILLER_AFTER); // only for images without alpha
	png_set_interlace_handling(png);
	png_read_update_info(png, info);
	w = static_cast<int>(png_get_image_width(png, info));
	h = static_cast<int>(png_get_image_height(png, info));
	const size_t pitch = png_get_rowbytes(png, info);
	if (pitch != static_cast<size_t>(w) * 4)
		png_error(png, "unsupported pixel format");
	rgba.resize(pitch * h);
	rows.resize(h);
	for (int y = 0; y < h; ++y)
		rows[y] = &rgba[pitch * y];
	png_read_image(png, rows.data());
	return true;
}

bool Encode(png_structp png, png_infop info, Stream &out, std::vector<png_bytep> &rows, int w, int h)
{
	if (setjmp(png_jmpbuf(png)) != 0)
		return false;
	png_set_write_fn(png, &out, WriteData, FlushData);
	png_set_IHDR(png, info, w, h, 8, PNG_COLOR_TYPE_RGB_ALPHA, PNG_INTERLACE_NONE, PNG_COMPRESSION_TYPE_DEFAULT, PNG_FILTER_TYPE_DEFAULT);
	png_set_rows(png, info, rows.data());
	png_write_png(png, info, PNG_TRANSFORM_IDENTITY, nullptr);
	return true;
}

} // namespace

bool LoadPngRGBA(Stream &in, std::vector<uint8_t> &rgba, int &w, int &h)
{
	png_structp png = png_create_read_struct(PNG_LIBPNG_VER_STRING, nullptr, OnError, OnWarning);
	if (png == nullptr)
		return false;
	png_infop info = png_create_info_struct(png);
	std::vector<png_bytep> rows;
	const bool ok = info != nullptr && Decode(png, info, in, rgba, rows, w, h);
	png_destroy_read_struct(&png, &info, nullptr);
	return ok;
}

bool SavePngRGBA(const char *path, const uint8_t *rgba, int w, int h, int pitch)
{
	const std::unique_ptr<Stream> out = OpenFile(path, "wb");
	if (out == nullptr)
		return false;
	png_structp png = png_create_write_struct(PNG_LIBPNG_VER_STRING, nullptr, OnError, OnWarning);
	if (png == nullptr)
		return false;
	png_infop info = png_create_info_struct(png);
	std::vector<png_bytep> rows(h);
	for (int y = 0; y < h; ++y)
		rows[y] = const_cast<png_bytep>(rgba + static_cast<size_t>(pitch) * y);
	const bool ok = info != nullptr && Encode(png, info, *out, rows, w, h);
	png_destroy_write_struct(&png, &info);
	return ok;
}

} // namespace devilution::host
