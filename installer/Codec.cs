using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace RneDistribution
{
    public static class Codec
    {
        private const int BufferSize = 64 * 1024;
        private const int GzipTrailerSize = 8;
        private const int MetadataLimit = 1024 * 1024;
        private static readonly byte[] PngSignature = { 137, 80, 78, 71, 13, 10, 26, 10 };
        private static readonly uint[] CrcTable = CreateCrcTable();

        public static void Apply(string source, string delta, string output, string kind, string expectedHash)
        {
            if (kind != "binary" && kind != "png")
                throw new ArgumentException("Expected codec kind 'binary' or 'png'.", "kind");
            if (expectedHash == null || expectedHash.Length != 64)
                throw new ArgumentException("Expected a hexadecimal SHA-256 hash.", "expectedHash");
            foreach (char digit in expectedHash)
            {
                if (!Uri.IsHexDigit(digit))
                    throw new ArgumentException("Expected a hexadecimal SHA-256 hash.", "expectedHash");
            }

            string destination = Path.GetFullPath(output);
            string temporary = Path.Combine(Path.GetDirectoryName(destination), ".rne-codec-" + Guid.NewGuid().ToString("N") + ".tmp");
            bool staged = false;
            try
            {
                using (FileStream decoded = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    staged = true;
                    using (GzipFileStream compressed = new GzipFileStream(delta))
                    using (DeltaReader reader = new DeltaReader(compressed))
                    {
                        if (kind == "binary")
                            ApplyBinary(source, reader, decoded);
                        else
                            ApplyPng(source, reader, decoded);
                    }
                }

                string actualHash;
                if (kind == "binary")
                {
                    using (FileStream decoded = File.OpenRead(temporary))
                    using (SHA256 sha = SHA256.Create())
                        actualHash = Hex(sha.ComputeHash(decoded));
                }
                else
                {
                    actualHash = RasterHash(temporary);
                }
                if (!String.Equals(expectedHash, actualHash, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("Decoded SHA-256 mismatch. Expected " + expectedHash + ", got " + actualHash + ".");

                if (File.Exists(destination))
                    File.Replace(temporary, destination, null);
                else
                    File.Move(temporary, destination);
                staged = false;
            }
            finally
            {
                if (staged)
                    File.Delete(temporary);
            }
        }

        public static string RasterHash(string path)
        {
            int width;
            int height;
            byte[] rgba = ReadRgba(path, out width, out height);
            using (SHA256 sha = SHA256.Create())
                return Hex(sha.ComputeHash(rgba));
        }

        private static string Hex(byte[] hash)
        {
            return BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant();
        }

        private static void ApplyBinary(string source, DeltaReader delta, Stream output)
        {
            delta.ExpectMagic("RNEDIFF1");
            int remaining = delta.ReadInt32();
            if (remaining < 0)
                throw new InvalidDataException("Negative binary target length.");

            byte[] bytes = new byte[BufferSize];
            byte[] oldBytes = new byte[BufferSize];
            long oldPosition = 0;
            using (FileStream old = File.OpenRead(source))
            {
                long oldLength = old.Length;
                while (remaining != 0)
                {
                    int diffCount = delta.ReadInt32();
                    int extraCount = delta.ReadInt32();
                    int seekAdjustment = delta.ReadInt32();
                    if (diffCount < 0 || extraCount < 0 || (long)diffCount + extraCount > remaining)
                        throw new InvalidDataException("Binary record exceeds the target bounds.");
                    if (diffCount == 0 && extraCount == 0 && seekAdjustment == 0)
                        throw new InvalidDataException("Empty binary record has no seek adjustment.");

                    for (int left = diffCount; left > 0;)
                    {
                        int count = Math.Min(left, bytes.Length);
                        delta.Read(bytes, count);
                        long end = checked(oldPosition + count);
                        long from = Math.Max(oldPosition, 0);
                        long to = Math.Min(end, oldLength);
                        if (from < to)
                        {
                            int overlap = (int)(to - from);
                            int offset = (int)(from - oldPosition);
                            old.Position = from;
                            ReadExactly(old, oldBytes, overlap);
                            for (int index = 0; index < overlap; index++)
                                bytes[offset + index] = unchecked((byte)(bytes[offset + index] + oldBytes[index]));
                        }
                        output.Write(bytes, 0, count);
                        oldPosition = end;
                        left -= count;
                    }

                    for (int left = extraCount; left > 0;)
                    {
                        int count = Math.Min(left, bytes.Length);
                        delta.Read(bytes, count);
                        output.Write(bytes, 0, count);
                        left -= count;
                    }
                    oldPosition = checked(oldPosition + seekAdjustment);
                    remaining -= diffCount + extraCount;
                }
            }
            delta.ExpectEnd();
        }

        private static void ApplyPng(string source, DeltaReader delta, Stream output)
        {
            delta.ExpectMagic("RNEPIX01");
            int width = delta.ReadInt32();
            int height = delta.ReadInt32();
            int pixelCount = RasterLength(width, height) / 4;
            int changed = delta.ReadInt32();
            int metadataLength = delta.ReadInt32();
            if (changed < 0 || changed > pixelCount)
                throw new InvalidDataException("PNG changed count exceeds the raster bounds.");
            if (metadataLength < 0 || metadataLength > MetadataLimit)
                throw new InvalidDataException("PNG metadata exceeds the size limit.");

            byte[] metadata = new byte[metadataLength];
            delta.Read(metadata, metadata.Length);
            ValidateMetadata(metadata);

            int sourceWidth;
            int sourceHeight;
            byte[] rgba = ReadRgba(source, out sourceWidth, out sourceHeight);
            if (width != sourceWidth || height != sourceHeight)
                throw new InvalidDataException("PNG source and delta dimensions differ.");

            byte[] mask = new byte[(pixelCount + 7) / 8];
            delta.Read(mask, mask.Length);
            byte[] pixel = new byte[4];
            for (int index = 0; index < pixelCount; index++)
            {
                if ((mask[index / 8] & (0x80 >> (index % 8))) == 0)
                    continue;
                if (changed == 0)
                    throw new InvalidDataException("PNG mask contains more pixels than declared.");
                delta.Read(pixel, pixel.Length);
                Buffer.BlockCopy(pixel, 0, rgba, index * 4, pixel.Length);
                changed--;
            }
            if (changed != 0)
                throw new InvalidDataException("PNG mask contains fewer pixels than declared.");
            delta.ExpectEnd();

            // WPF's non-premultiplied 32-bit format stores blue before red.
            SwapRedBlue(rgba);
            BitmapSource bitmap = BitmapSource.Create(width, height, 96, 96, PixelFormats.Bgra32, null, rgba, width * 4);
            PngBitmapEncoder encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(bitmap));
            using (MemoryStream encoded = new MemoryStream())
            {
                encoder.Save(encoded);
                encoded.Position = 0;
                CopyPng(encoded, output, metadata);
            }
        }

        private static byte[] ReadRgba(string path, out int width, out int height)
        {
            using (MemoryStream filtered = new MemoryStream())
            {
                int grayKey;
                using (FileStream file = File.OpenRead(path))
                    grayKey = CopyPng(file, filtered, null);
                filtered.Position = 0;

                PngBitmapDecoder decoder = new PngBitmapDecoder(filtered,
                    BitmapCreateOptions.PreservePixelFormat | BitmapCreateOptions.IgnoreColorProfile, BitmapCacheOption.OnLoad);
                BitmapSource frame = decoder.Frames[0];
                BitmapSource bitmap = frame;
                width = bitmap.PixelWidth;
                height = bitmap.PixelHeight;
                byte[] rgba = new byte[RasterLength(width, height)];
                if (bitmap.Format != PixelFormats.Bgra32)
                    bitmap = new FormatConvertedBitmap(bitmap, PixelFormats.Bgra32, null, 0);
                bitmap.CopyPixels(rgba, width * 4, 0);
                if (grayKey >= 0)
                    RestoreGrayTransparency(frame, rgba, grayKey);
                SwapRedBlue(rgba);
                return rgba;
            }
        }

        private static void RestoreGrayTransparency(BitmapSource frame, byte[] pixels, int key)
        {
            if (frame.Format != PixelFormats.Gray16)
            {
                for (int offset = 0; offset < pixels.Length; offset += 4)
                {
                    if (pixels[offset] == key)
                        pixels[offset + 3] = 0;
                }
                return;
            }

            // Compare the original 16-bit samples before their reduction to 8 bits.
            int width = frame.PixelWidth;
            byte[] row = new byte[width * 2];
            for (int y = 0; y < frame.PixelHeight; y++)
            {
                frame.CopyPixels(new Int32Rect(0, y, width, 1), row, row.Length, 0);
                for (int x = 0; x < width; x++)
                {
                    int sample = row[x * 2] | (row[x * 2 + 1] << 8);
                    if (sample == key)
                        pixels[(y * width + x) * 4 + 3] = 0;
                }
            }
        }

        private static int RasterLength(int width, int height)
        {
            long pixels = (long)width * height;
            if (width <= 0 || height <= 0 || pixels > Int32.MaxValue / 4)
                throw new InvalidDataException("PNG dimensions exceed the raster bounds.");
            return (int)pixels * 4;
        }

        private static void SwapRedBlue(byte[] pixels)
        {
            for (int offset = 0; offset < pixels.Length; offset += 4)
            {
                byte red = pixels[offset];
                pixels[offset] = pixels[offset + 2];
                pixels[offset + 2] = red;
            }
        }

        // A null metadata argument selects the pixel-read path. WPF receives only the
        // chunks needed for the raster. Grayscale tRNS is applied after decoding.
        private static int CopyPng(Stream input, Stream output, byte[] metadata)
        {
            byte[] signature = new byte[PngSignature.Length];
            ReadExactly(input, signature, signature.Length);
            for (int index = 0; index < signature.Length; index++)
            {
                if (signature[index] != PngSignature[index])
                    throw new InvalidDataException("Invalid PNG signature.");
            }
            output.Write(signature, 0, signature.Length);

            byte[] header = new byte[8];
            byte[] data = new byte[BufferSize];
            byte[] checksum = new byte[4];
            bool seenHeader = false;
            int paletteSize = 0;
            int colorType = -1;
            int bitDepth = 0;
            int grayKey = -1;
            bool seenTransparency = false;
            bool seenData = false;
            bool endedData = false;
            while (true)
            {
                ReadExactly(input, header, header.Length);
                uint length = BigEndian(header, 0);
                if (length > Int32.MaxValue || (long)length + 4 > input.Length - input.Position)
                    throw new InvalidDataException("Invalid PNG chunk length.");
                string type = Encoding.ASCII.GetString(header, 4, 4);
                if (!seenHeader && type != "IHDR")
                    throw new InvalidDataException("PNG must begin with IHDR.");
                if (seenData && type != "IDAT")
                    endedData = true;
                switch (type)
                {
                    case "IHDR":
                        if (seenHeader || length != 13)
                            throw new InvalidDataException("Invalid PNG IHDR chunk.");
                        seenHeader = true;
                        break;
                    case "PLTE":
                        if (paletteSize != 0 || seenTransparency || seenData || length == 0 || length > 768 ||
                            length % 3 != 0 || colorType == 0 || colorType == 4)
                            throw new InvalidDataException("Invalid PNG PLTE chunk.");
                        paletteSize = (int)length / 3;
                        break;
                    case "tRNS":
                        bool validTransparency = (colorType == 0 && length == 2) ||
                            (colorType == 2 && length == 6) ||
                            (colorType == 3 && length > 0 && length <= paletteSize);
                        if (seenTransparency || seenData || !validTransparency)
                            throw new InvalidDataException("Invalid PNG tRNS chunk.");
                        seenTransparency = true;
                        break;
                    case "IDAT":
                        if (endedData)
                            throw new InvalidDataException("PNG IDAT chunks must be consecutive.");
                        if (colorType == 3 && paletteSize == 0)
                            throw new InvalidDataException("Indexed PNG is missing its PLTE chunk.");
                        seenData = true;
                        break;
                    case "IEND":
                        if (!seenData || length != 0)
                            throw new InvalidDataException("Invalid PNG IEND chunk.");
                        break;
                    default:
                        if (header[4] < 'a' || header[4] > 'z')
                            throw new InvalidDataException("Unsupported critical PNG chunk " + type + ".");
                        input.Seek((long)length + 4, SeekOrigin.Current);
                        continue;
                }

                // WPF zeroes the gray sample at the transparency key. Keep the key
                // separately so raw RGBA preserves the sample even when alpha is zero.
                bool grayTransparency = type == "tRNS" && colorType == 0;
                if (!grayTransparency)
                    output.Write(header, 0, header.Length);
                uint crc = UpdateCrc(UInt32.MaxValue, header, 4, 4);
                for (int left = (int)length; left > 0;)
                {
                    int count = Math.Min(left, data.Length);
                    ReadExactly(input, data, count);
                    if (type == "IHDR")
                    {
                        RasterLength(unchecked((int)BigEndian(data, 0)), unchecked((int)BigEndian(data, 4)));
                        bitDepth = data[8];
                        colorType = data[9];
                        if (colorType == 0 && bitDepth != 1 && bitDepth != 2 && bitDepth != 4 && bitDepth != 8 && bitDepth != 16)
                            throw new InvalidDataException("Invalid grayscale PNG bit depth.");
                        if (metadata != null && (bitDepth != 8 || colorType != 6))
                            throw new InvalidDataException("WPF did not encode an 8-bit RGBA PNG.");
                    }
                    if (grayTransparency)
                    {
                        grayKey = (data[0] << 8) | data[1];
                        if (bitDepth != 16)
                        {
                            int maxSample = (1 << bitDepth) - 1;
                            if (grayKey > maxSample)
                                throw new InvalidDataException("PNG transparency key exceeds the grayscale sample range.");
                            grayKey = grayKey * 255 / maxSample;
                        }
                    }
                    crc = UpdateCrc(crc, data, 0, count);
                    if (!grayTransparency)
                        output.Write(data, 0, count);
                    left -= count;
                }
                ReadExactly(input, checksum, checksum.Length);
                if ((crc ^ UInt32.MaxValue) != BigEndian(checksum, 0))
                    throw new InvalidDataException("Invalid CRC for PNG chunk " + type + ".");
                if (!grayTransparency)
                    output.Write(checksum, 0, checksum.Length);
                if (type == "IHDR" && metadata != null)
                    output.Write(metadata, 0, metadata.Length);
                if (type == "IEND")
                {
                    if (input.Position != input.Length)
                        throw new InvalidDataException("Unexpected data after PNG IEND.");
                    return grayKey;
                }
            }
        }

        private static void ValidateMetadata(byte[] metadata)
        {
            HashSet<string> seen = new HashSet<string>(StringComparer.Ordinal);
            for (int offset = 0; offset < metadata.Length;)
            {
                int remaining = metadata.Length - offset;
                if (remaining < 12)
                    throw new InvalidDataException("Truncated PNG metadata chunk.");
                uint size = BigEndian(metadata, offset);
                if (size > remaining - 12)
                    throw new InvalidDataException("Invalid PNG metadata chunk length.");
                int length = (int)size;
                int data = offset + 8;
                string type = Encoding.ASCII.GetString(metadata, offset + 4, 4);
                if (!seen.Add(type))
                    throw new InvalidDataException("Duplicate PNG metadata chunk " + type + ".");

                bool valid;
                switch (type)
                {
                    case "cHRM":
                        valid = length == 32;
                        break;
                    case "gAMA":
                        valid = length == 4 && BigEndian(metadata, data) != 0;
                        break;
                    case "iCCP":
                        int nameLength = 0;
                        while (nameLength < length && nameLength < 80 && metadata[data + nameLength] != 0)
                            nameLength++;
                        // The remaining data is a NUL separator, method byte, and a zlib stream.
                        valid = nameLength >= 1 && nameLength <= 79 && length - nameLength >= 10 &&
                            metadata[data + nameLength] == 0 && metadata[data + nameLength + 1] == 0;
                        break;
                    case "sRGB":
                        valid = length == 1 && metadata[data] <= 3;
                        break;
                    case "pHYs":
                        valid = length == 9 && metadata[data + 8] <= 1;
                        break;
                    default:
                        throw new InvalidDataException("Unsupported PNG metadata chunk " + type + ".");
                }
                if (!valid)
                    throw new InvalidDataException("Invalid PNG metadata chunk " + type + ".");

                uint crc = UpdateCrc(UInt32.MaxValue, metadata, offset + 4, length + 4) ^ UInt32.MaxValue;
                if (crc != BigEndian(metadata, data + length))
                    throw new InvalidDataException("Invalid CRC for PNG metadata chunk " + type + ".");
                offset += length + 12;
            }
        }

        private static uint BigEndian(byte[] bytes, int offset)
        {
            return ((uint)bytes[offset] << 24) | ((uint)bytes[offset + 1] << 16) |
                ((uint)bytes[offset + 2] << 8) | bytes[offset + 3];
        }

        private static uint LittleEndian(byte[] bytes, int offset)
        {
            return bytes[offset] | ((uint)bytes[offset + 1] << 8) |
                ((uint)bytes[offset + 2] << 16) | ((uint)bytes[offset + 3] << 24);
        }

        private static void ReadExactly(Stream stream, byte[] bytes, int count)
        {
            for (int offset = 0; offset < count;)
            {
                int read = stream.Read(bytes, offset, count - offset);
                if (read == 0)
                    throw new EndOfStreamException("Unexpected end of codec input.");
                offset += read;
            }
        }

        private static uint[] CreateCrcTable()
        {
            uint[] table = new uint[256];
            for (uint index = 0; index < table.Length; index++)
            {
                uint crc = index;
                for (int bit = 0; bit < 8; bit++)
                    crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320u : crc >> 1;
                table[index] = crc;
            }
            return table;
        }

        private static uint UpdateCrc(uint crc, byte[] bytes, int offset, int count)
        {
            for (int end = offset + count; offset < end; offset++)
                crc = CrcTable[(crc ^ bytes[offset]) & 255] ^ (crc >> 8);
            return crc;
        }

        private sealed class DeltaReader : IDisposable
        {
            private readonly GzipFileStream file;
            private readonly BufferedStream gzip;
            private readonly byte[] trailer = new byte[GzipTrailerSize];
            private readonly byte[] field = new byte[8];
            private uint crc = UInt32.MaxValue;
            private uint length;

            public DeltaReader(GzipFileStream file)
            {
                if (file.Length < 18)
                    throw new InvalidDataException("Truncated gzip delta.");
                this.file = file;
                file.Position = file.TrailerStart;
                ReadExactly(file, trailer, trailer.Length);
                file.Position = 0;
                gzip = new BufferedStream(new GZipStream(file, CompressionMode.Decompress, true), BufferSize);
            }

            public void Read(byte[] bytes, int count)
            {
                ReadExactly(gzip, bytes, count);
                crc = UpdateCrc(crc, bytes, 0, count);
                length = unchecked(length + (uint)count);
            }

            public int ReadInt32()
            {
                Read(field, 4);
                return unchecked((int)LittleEndian(field, 0));
            }

            public void ExpectMagic(string expected)
            {
                Read(field, field.Length);
                if (Encoding.ASCII.GetString(field) != expected)
                    throw new InvalidDataException("Invalid delta signature. Expected " + expected + ".");
            }

            public void ExpectEnd()
            {
                if (gzip.ReadByte() != -1)
                    throw new InvalidDataException("Unexpected data after the end of the delta.");
                if (file.Position != file.Length)
                    throw new InvalidDataException("Unexpected data after the gzip member.");
                // .NET Framework can return EOF for a truncated gzip member.
                if ((crc ^ UInt32.MaxValue) != LittleEndian(trailer, 0) || length != LittleEndian(trailer, 4))
                    throw new InvalidDataException("Invalid gzip delta checksum or length.");
            }

            public void Dispose()
            {
                gzip.Dispose();
            }
        }

        private sealed class GzipFileStream : FileStream
        {
            public readonly long TrailerStart;

            public GzipFileStream(string path)
                : base(path, FileMode.Open, FileAccess.Read, FileShare.Read)
            {
                TrailerStart = Length - GzipTrailerSize;
            }

            public override int Read(byte[] buffer, int offset, int count)
            {
                // Prevent inflater read-ahead from hiding bytes after the member.
                long beforeTrailer = TrailerStart - Position;
                int limit = beforeTrailer > 0 ? (int)Math.Min(count, beforeTrailer) : Math.Min(count, 1);
                return base.Read(buffer, offset, limit);
            }
        }
    }
}
