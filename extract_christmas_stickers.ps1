$ErrorActionPreference = "Stop"

$csharp = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class ChromaExtractor
{
    private static byte ClampByte(double v)
    {
        if (v < 0) return 0;
        if (v > 255) return 255;
        return (byte)Math.Round(v);
    }

    public static Bitmap RemoveCobaltBackground(Bitmap src)
    {
        int w = src.Width;
        int h = src.Height;

        Bitmap bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.DrawImage(src, 0, 0, w, h);
        }

        // Sample average background from 4 corner patches (10x10)
        double bgR = 0, bgG = 0, bgB = 0;
        int cnt = 0;
        int[,] corners = new int[,] { { 0, 0 }, { w - 10, 0 }, { 0, h - 10 }, { w - 10, h - 10 } };
        for (int c = 0; c < 4; c++)
        {
            for (int y = corners[c, 1]; y < corners[c, 1] + 10; y++)
            {
                for (int x = corners[c, 0]; x < corners[c, 0] + 10; x++)
                {
                    Color px = bmp.GetPixel(x, y);
                    bgR += px.R;
                    bgG += px.G;
                    bgB += px.B;
                    cnt++;
                }
            }
        }
        bgR /= cnt;
        bgG /= cnt;
        bgB /= cnt;

        BitmapData data = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        int byteCount = Math.Abs(data.Stride) * h;
        byte[] buf = new byte[byteCount];
        Marshal.Copy(data.Scan0, buf, 0, byteCount);

        double bgDistScale = 1.0;

        for (int y = 0; y < h; y++)
        {
            int row = y * data.Stride;
            for (int x = 0; x < w; x++)
            {
                int i = row + x * 4;
                double b = buf[i];
                double g = buf[i + 1];
                double r = buf[i + 2];

                // Cobalt dominance metric: strongly positive on blue background, strongly negative on warm cream/red/green/brown/gold
                double blueDom = b - Math.Max(r, g);
                double dr = r - bgR;
                double dg = g - bgG;
                double db = b - bgB;
                double dist = Math.Sqrt(dr * dr + dg * dg + db * db) * bgDistScale;

                double alpha;
                if (dist < 42.0 && blueDom > 30.0)
                {
                    alpha = 0.0;
                }
                else if (blueDom > 70.0)
                {
                    alpha = 0.0;
                }
                else if (blueDom > 8.0)
                {
                    // Smooth anti-aliased edge ramp using blue dominance
                    double t = (blueDom - 8.0) / (70.0 - 8.0);
                    alpha = 1.0 - t;
                    // Also factor in Euclidean distance from cream sticker edge (#FFF7EB)
                    if (dist < 95.0 && t > 0.3) alpha *= 0.45;
                }
                else
                {
                    alpha = 1.0;
                }

                // Decontaminate blue spill on semi-transparent fringe pixels
                if (alpha > 0.0 && alpha < 0.99)
                {
                    // Estimate foreground warm color by removing background contribution
                    double invA = 1.0 / Math.Max(alpha, 0.15);
                    double fgR = (r - (1.0 - alpha) * bgR) * invA;
                    double fgG = (g - (1.0 - alpha) * bgG) * invA;
                    double fgB = (b - (1.0 - alpha) * bgB) * invA;

                    // Clamp spill so fringe matches warm cream sticker border smoothly
                    double maxRG = Math.Max(fgR, fgG);
                    if (fgB > maxRG) fgB = maxRG * 0.95;

                    buf[i] = ClampByte(fgB);
                    buf[i + 1] = ClampByte(fgG);
                    buf[i + 2] = ClampByte(fgR);
                    buf[i + 3] = ClampByte(alpha * 255.0);
                }
                else if (alpha == 0.0)
                {
                    buf[i] = 0;
                    buf[i + 1] = 0;
                    buf[i + 2] = 0;
                    buf[i + 3] = 0;
                }
                else
                {
                    // Subtle fringe cleanup on barely-opaque edge pixels with leftover blue tint
                    if (b > r + 4 && b > g + 4 && (r + g) > 360)
                    {
                        buf[i] = ClampByte((r + g) * 0.46);
                    }
                    buf[i + 3] = 255;
                }
            }
        }

        Marshal.Copy(buf, 0, data.Scan0, byteCount);
        bmp.UnlockBits(data);
        return bmp;
    }

    public static Bitmap CropTight(Bitmap src, int x0, int y0, int x1, int y1, int pad = 4)
    {
        int minX = x1, minY = y1, maxX = x0, maxY = y0;
        bool found = false;
        for (int y = Math.Max(0, y0); y < Math.Min(src.Height, y1); y++)
        {
            for (int x = Math.Max(0, x0); x < Math.Min(src.Width, x1); x++)
            {
                if (src.GetPixel(x, y).A > 20)
                {
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                    found = true;
                }
            }
        }
        if (!found) throw new Exception("No opaque pixels found in region!");
        minX = Math.Max(0, minX - pad);
        minY = Math.Max(0, minY - pad);
        maxX = Math.Min(src.Width - 1, maxX + pad);
        maxY = Math.Min(src.Height - 1, maxY + pad);
        int cw = maxX - minX + 1;
        int ch = maxY - minY + 1;
        Bitmap outBmp = new Bitmap(cw, ch, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(outBmp))
        {
            g.DrawImage(src, new Rectangle(0, 0, cw, ch), new Rectangle(minX, minY, cw, ch), GraphicsUnit.Pixel);
        }
        return outBmp;
    }

    public static List<Rectangle> FindComponents(Bitmap bmp, int minArea)
    {
        int w = bmp.Width;
        int h = bmp.Height;
        bool[] visited = new bool[w * h];
        List<Rectangle> rects = new List<Rectangle>();
        int[] qx = new int[w * h];
        int[] qy = new int[w * h];

        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int idx = y * w + x;
                if (visited[idx] || bmp.GetPixel(x, y).A <= 25) continue;
                int head = 0, tail = 0;
                qx[tail] = x; qy[tail] = y; tail++;
                visited[idx] = true;
                int minX = x, maxX = x, minY = y, maxY = y;
                while (head < tail)
                {
                    int cx = qx[head];
                    int cy = qy[head];
                    head++;
                    if (cx < minX) minX = cx;
                    if (cx > maxX) maxX = cx;
                    if (cy < minY) minY = cy;
                    if (cy > maxY) maxY = cy;
                    for (int dy = -1; dy <= 1; dy++)
                    {
                        int ny = cy + dy;
                        if (ny < 0 || ny >= h) continue;
                        for (int dx = -1; dx <= 1; dx++)
                        {
                            int nx = cx + dx;
                            if (nx < 0 || nx >= w) continue;
                            int nidx = ny * w + nx;
                            if (!visited[nidx] && bmp.GetPixel(nx, ny).A > 25)
                            {
                                visited[nidx] = true;
                                qx[tail] = nx; qy[tail] = ny; tail++;
                            }
                        }
                    }
                }
                if (tail >= minArea)
                {
                    rects.Add(Rectangle.FromLTRB(minX, minY, maxX + 1, maxY + 1));
                }
            }
        }
        return rects;
    }

    public static void ExtractSheetByComponents(string srcPath, string outDir, string[] names)
    {
        using (Bitmap orig = new Bitmap(srcPath))
        using (Bitmap clean = RemoveCobaltBackground(orig))
        {
            int w = clean.Width;
            int h = clean.Height;
            int hw = w / 2;
            int hh = h / 2;
            // Quadrant crops: TL, TR, BL, BR
            int[,] quads = new int[,]
            {
                { 0, 0, hw, hh },
                { hw, 0, w, hh },
                { 0, hh, hw, h },
                { hw, hh, w, h }
            };
            for (int q = 0; q < 4; q++)
            {
                using (Bitmap crop = CropTight(clean, quads[q, 0], quads[q, 1], quads[q, 2], quads[q, 3], 6))
                {
                    string outPath = Path.Combine(outDir, names[q] + ".png");
                    crop.Save(outPath, ImageFormat.Png);
                    Console.WriteLine("Saved " + outPath + " (" + crop.Width + "x" + crop.Height + ")");
                }
            }
        }
    }

    public static Bitmap ExtractComponentMasked(Bitmap src, int[] labels, int targetLabel, Rectangle r, int pad = 4)
    {
        int cw = r.Width + pad * 2;
        int ch = r.Height + pad * 2;
        Bitmap outBmp = new Bitmap(cw, ch, PixelFormat.Format32bppArgb);
        int w = src.Width;
        for (int y = r.Top; y < r.Bottom; y++)
        {
            for (int x = r.Left; x < r.Right; x++)
            {
                if (labels[y * w + x] == targetLabel)
                {
                    outBmp.SetPixel(x - r.Left + pad, y - r.Top + pad, src.GetPixel(x, y));
                }
            }
        }
        return outBmp;
    }

    public static void ExtractBannerAndSparkles(string srcPath, string outDir)
    {
        using (Bitmap orig = new Bitmap(srcPath))
        using (Bitmap clean = RemoveCobaltBackground(orig))
        {
            int w = clean.Width;
            int h = clean.Height;
            int[] labels = new int[w * h];
            var rects = new List<Tuple<int, Rectangle, int>>(); // (label, rect, area)
            int[] qx = new int[w * h];
            int[] qy = new int[w * h];
            int curLabel = 0;

            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    int idx = y * w + x;
                    if (labels[idx] != 0 || clean.GetPixel(x, y).A <= 25) continue;
                    curLabel++;
                    int head = 0, tail = 0;
                    qx[tail] = x; qy[tail] = y; tail++;
                    labels[idx] = curLabel;
                    int minX = x, maxX = x, minY = y, maxY = y;
                    while (head < tail)
                    {
                        int cx = qx[head];
                        int cy = qy[head];
                        head++;
                        if (cx < minX) minX = cx;
                        if (cx > maxX) maxX = cx;
                        if (cy < minY) minY = cy;
                        if (cy > maxY) maxY = cy;
                        for (int dy = -1; dy <= 1; dy++)
                        {
                            int ny = cy + dy;
                            if (ny < 0 || ny >= h) continue;
                            for (int dx = -1; dx <= 1; dx++)
                            {
                                int nx = cx + dx;
                                if (nx < 0 || nx >= w) continue;
                                int nidx = ny * w + nx;
                                if (labels[nidx] == 0 && clean.GetPixel(nx, ny).A > 25)
                                {
                                    labels[nidx] = curLabel;
                                    qx[tail] = nx; qy[tail] = ny; tail++;
                                }
                            }
                        }
                    }
                    if (tail >= 250)
                    {
                        rects.Add(Tuple.Create(curLabel, Rectangle.FromLTRB(minX, minY, maxX + 1, maxY + 1), tail));
                    }
                }
            }

            rects.Sort((a, b) => b.Item3.CompareTo(a.Item3));
            Console.WriteLine("Banner components found: " + rects.Count);

            // Largest component is "Merry Christmas" title
            var titleComp = rects[0];
            using (Bitmap titleBmp = ExtractComponentMasked(clean, labels, titleComp.Item1, titleComp.Item2, 4))
            {
                string p = Path.Combine(outDir, "merry_christmas_title.png");
                titleBmp.Save(p, ImageFormat.Png);
                Console.WriteLine("Saved " + p + " (" + titleBmp.Width + "x" + titleBmp.Height + ")");
            }

            // Save sparkles (components 1..3)
            int sIdx = 1;
            for (int i = 1; i < rects.Count && sIdx <= 3; i++)
            {
                var sc = rects[i];
                using (Bitmap sb = ExtractComponentMasked(clean, labels, sc.Item1, sc.Item2, 4))
                {
                    string p = Path.Combine(outDir, "sparkle_" + sIdx + ".png");
                    sb.Save(p, ImageFormat.Png);
                    Console.WriteLine("Saved " + p + " (" + sb.Width + "x" + sb.Height + ")");
                }
                sIdx++;
            }
        }
    }
}
'@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies "System.Drawing"

$artifactDir = "C:\Users\pheen\.gemini\antigravity\brain\d2af853f-8f27-4b94-a0d1-d5de0bac2e19"
$outDir = Join-Path $PSScriptRoot "assets\christmas_stickers"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

[ChromaExtractor]::ExtractBannerAndSparkles(
    (Join-Path $artifactDir "merry_christmas_banner_1798049928995.jpg"),
    $outDir
)

[ChromaExtractor]::ExtractSheetByComponents(
    (Join-Path $artifactDir "christmas_mascots_2x2_stickers_1798049933627.jpg"),
    $outDir,
    @("bear_santa", "reindeer", "snowman", "gingerbread")
)

[ChromaExtractor]::ExtractSheetByComponents(
    (Join-Path $artifactDir "christmas_photobooth_sticker_sheet_1798049929904.jpg"),
    $outDir,
    @("tree", "gifts", "candy_cane", "bow")
)

Write-Host "All Christmas stickers extracted cleanly!"
