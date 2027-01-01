// Netmend UI controls: owner-drawn WinForms controls for the dark, right-to-left interface.
// Kept C# 5 compatible because Windows PowerShell 5.1 compiles it with the .NET Framework compiler.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace NetmendUI
{
    public static class Palette
    {
        public static readonly Color Page = Color.FromArgb(10, 14, 20);
        public static readonly Color Card = Color.FromArgb(16, 23, 32);
        public static readonly Color Surface = Color.FromArgb(19, 29, 41);
        public static readonly Color Track = Color.FromArgb(30, 42, 56);
        public static readonly Color Hairline = Color.FromArgb(30, 42, 56);
        public static readonly Color HairlineStrong = Color.FromArgb(42, 58, 76);
        public static readonly Color LogBg = Color.FromArgb(8, 13, 20);
        public static readonly Color TextPrimary = Color.FromArgb(238, 240, 245);
        public static readonly Color TextSecondary = Color.FromArgb(165, 173, 188);
        public static readonly Color TextMuted = Color.FromArgb(134, 145, 163);
        public static readonly Color Accent = Color.FromArgb(91, 157, 255);
        public static readonly Color AccentSoft = Color.FromArgb(127, 180, 255);
        public static readonly Color Ok = Color.FromArgb(76, 195, 138);
        public static readonly Color Warn = Color.FromArgb(224, 164, 58);
        public static readonly Color Fail = Color.FromArgb(248, 113, 113);
        public static readonly Color Tile = Color.FromArgb(14, 20, 27);
    }

    public static class Gfx
    {
        // Pixel scale for the current process DPI (1.0 at 96 DPI). Fonts in points scale on their own;
        // owner-drawn metrics use this value so paddings and radii follow the same rhythm.
        public static float Scale = 1f;

        public static int Px(float value)
        {
            return (int)Math.Round(value * Scale);
        }

        public static float Pxf(float value)
        {
            return value * Scale;
        }

        public static GraphicsPath RoundRect(RectangleF r, float radius)
        {
            float max = Math.Min(r.Width, r.Height) / 2f;
            if (radius > max) radius = max;
            if (radius < 0f) radius = 0f;
            GraphicsPath path = new GraphicsPath();
            if (radius <= 0.1f)
            {
                path.AddRectangle(r);
                return path;
            }
            float d = radius * 2f;
            path.AddArc(r.X, r.Y, d, d, 180f, 90f);
            path.AddArc(r.Right - d, r.Y, d, d, 270f, 90f);
            path.AddArc(r.Right - d, r.Bottom - d, d, d, 0f, 90f);
            path.AddArc(r.X, r.Bottom - d, d, d, 90f, 90f);
            path.CloseFigure();
            return path;
        }

        public static Color Blend(Color foreground, Color background, double amount)
        {
            if (amount < 0.0) amount = 0.0;
            if (amount > 1.0) amount = 1.0;
            int r = (int)Math.Round(background.R + (foreground.R - background.R) * amount);
            int g = (int)Math.Round(background.G + (foreground.G - background.G) * amount);
            int b = (int)Math.Round(background.B + (foreground.B - background.B) * amount);
            return Color.FromArgb(r, g, b);
        }

        public static void Configure(Graphics g)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        }

        public static Color StateColor(int state)
        {
            if (state == 1) return Palette.Ok;
            if (state == 2) return Palette.Warn;
            if (state == 3) return Palette.Fail;
            return Palette.Accent;
        }
    }

    public class RoundedPanel : Panel
    {
        private Color fillColor = Palette.Card;
        private Color borderColor = Palette.Hairline;
        private int cornerRadius = 18;
        private bool drawBorder = true;

        public Color FillColor { get { return fillColor; } set { fillColor = value; Invalidate(); } }
        public Color BorderColor { get { return borderColor; } set { borderColor = value; Invalidate(); } }
        public int CornerRadius { get { return cornerRadius; } set { cornerRadius = value; Invalidate(); } }
        public bool DrawBorder { get { return drawBorder; } set { drawBorder = value; Invalidate(); } }

        public RoundedPanel()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Palette.Page;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Gfx.Configure(g);
            float radius = Gfx.Pxf(cornerRadius);
            RectangleF rect = new RectangleF(0.5f, 0.5f, Width - 1f, Height - 1f);
            using (GraphicsPath path = Gfx.RoundRect(rect, radius))
            {
                using (SolidBrush b = new SolidBrush(fillColor)) g.FillPath(b, path);
                if (drawBorder)
                {
                    using (Pen p = new Pen(borderColor, 1f)) g.DrawPath(p, path);
                }
            }
        }
    }

    public class PillButton : Button
    {
        private int styleKind = 0;
        private int cornerRadius = 10;
        private bool hovering = false;
        private bool pressing = false;
        private string hint = "";
        private Font hintFont;

        // 0 = primary, 1 = secondary, 2 = ghost
        public int StyleKind { get { return styleKind; } set { styleKind = value; Invalidate(); } }
        public int CornerRadius { get { return cornerRadius; } set { cornerRadius = value; Invalidate(); } }
        public string Hint { get { return hint; } set { hint = value ?? ""; Invalidate(); } }
        public Font HintFont { get { return hintFont; } set { hintFont = value; Invalidate(); } }

        public PillButton()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor | ControlStyles.Selectable, true);
            FlatStyle = FlatStyle.Flat;
            FlatAppearance.BorderSize = 0;
            FlatAppearance.MouseOverBackColor = Color.Transparent;
            FlatAppearance.MouseDownBackColor = Color.Transparent;
            UseVisualStyleBackColor = false;
            BackColor = Palette.Page;
            Cursor = Cursors.Hand;
            TabStop = true;
        }

        protected override void OnMouseEnter(EventArgs e) { hovering = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hovering = false; pressing = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) { pressing = true; Invalidate(); } base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { pressing = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnEnabledChanged(EventArgs e) { hovering = false; pressing = false; Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Gfx.Configure(g);

            float inset = Gfx.Px(2);
            float radius = Gfx.Pxf(cornerRadius);
            RectangleF rect = new RectangleF(0.5f, 0.5f, Width - 1f, Height - 1f);

            // Clear every pixel first: outside the rounded corners the page background must show through.
            using (SolidBrush bgBrush = new SolidBrush(BackColor)) g.FillRectangle(bgBrush, ClientRectangle);

            Color bg;
            Color fg;
            bool hasBorder = false;
            Color border = Palette.HairlineStrong;

            if (styleKind == 0)
            {
                if (!Enabled)
                {
                    bg = Color.FromArgb(30, 41, 54);
                    fg = Palette.TextMuted;
                }
                else if (pressing)
                {
                    bg = Color.FromArgb(210, 218, 230);
                    fg = Palette.Page;
                }
                else if (hovering)
                {
                    bg = Color.White;
                    fg = Palette.Page;
                }
                else
                {
                    bg = Palette.TextPrimary;
                    fg = Palette.Page;
                }
            }
            else if (styleKind == 1)
            {
                hasBorder = true;
                if (!Enabled)
                {
                    bg = Color.FromArgb(20, 29, 40);
                    fg = Palette.TextMuted;
                    border = Palette.Hairline;
                }
                else if (pressing)
                {
                    bg = Color.FromArgb(20, 30, 41);
                    fg = Palette.TextPrimary;
                }
                else if (hovering)
                {
                    bg = Color.FromArgb(30, 44, 59);
                    fg = Palette.TextPrimary;
                }
                else
                {
                    bg = Color.FromArgb(24, 35, 47);
                    fg = Palette.TextPrimary;
                }
            }
            else
            {
                if (!Enabled)
                {
                    bg = BackColor;
                    fg = Palette.TextMuted;
                }
                else if (pressing)
                {
                    bg = Color.FromArgb(20, 30, 41);
                    fg = Palette.TextPrimary;
                }
                else if (hovering)
                {
                    bg = Color.FromArgb(24, 35, 47);
                    fg = Palette.TextPrimary;
                }
                else
                {
                    bg = BackColor;
                    fg = Palette.TextSecondary;
                }
            }

            RectangleF shape = new RectangleF(0.5f, 0.5f, Width - 1f, Height - 1f);
            using (GraphicsPath path = Gfx.RoundRect(shape, radius))
            {
                using (SolidBrush b = new SolidBrush(bg)) g.FillPath(b, path);
                if (hasBorder)
                {
                    using (Pen p = new Pen(border, 1f)) g.DrawPath(p, path);
                }
                if (Focused && Enabled && ShowFocusCues)
                {
                    RectangleF ringRect = new RectangleF(inset, inset, Width - inset * 2f - 0.5f, Height - inset * 2f - 0.5f);
                    using (GraphicsPath ring = Gfx.RoundRect(ringRect, Math.Max(2f, radius - inset)))
                    using (Pen rp = new Pen(Palette.AccentSoft, 1.6f))
                    {
                        g.DrawPath(rp, ring);
                    }
                }
            }

            TextFormatFlags flags = TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.RightToLeft | TextFormatFlags.NoPrefix;
            int textLeft = Gfx.Px(10);
            int textRight = Width - Gfx.Px(10);

            // Keyboard shortcut keycap on the trailing (left) edge in the RTL layout.
            if (!string.IsNullOrEmpty(hint) && hintFont != null && Enabled)
            {
                Size hs = TextRenderer.MeasureText(g, hint, hintFont, new Size(Gfx.Px(80), Gfx.Px(30)), TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
                int kh = Gfx.Px(22);
                int kw = hs.Width + Gfx.Px(12);
                int kx = Gfx.Px(12);
                int ky = (Height - kh) / 2;
                RectangleF krect = new RectangleF(kx, ky, kw, kh);
                Color kb;
                Color kborder;
                Color kfg;
                if (styleKind == 0)
                {
                    kb = Gfx.Blend(fg, bg, 0.10);
                    kborder = Gfx.Blend(fg, bg, 0.26);
                    kfg = fg;
                }
                else
                {
                    kb = Color.FromArgb(24, 35, 47);
                    kborder = Palette.HairlineStrong;
                    kfg = Palette.TextSecondary;
                }
                using (GraphicsPath kp = Gfx.RoundRect(krect, Gfx.Pxf(5)))
                {
                    using (SolidBrush kbBrush = new SolidBrush(kb)) g.FillPath(kbBrush, kp);
                    using (Pen kpPen = new Pen(kborder, 1f)) g.DrawPath(kpPen, kp);
                }
                Rectangle ktr = new Rectangle((int)krect.X, (int)krect.Y, (int)krect.Width, (int)krect.Height);
                TextRenderer.DrawText(g, hint, hintFont, ktr, kfg, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
                textLeft = kx + kw + Gfx.Px(6);
            }

            Rectangle textRect = new Rectangle(textLeft, (pressing && Enabled) ? Gfx.Px(1) : 0, Math.Max(Gfx.Px(10), textRight - textLeft), Height);
            TextRenderer.DrawText(g, Text, Font, textRect, fg, flags);
        }
    }

    public class MetricChip : Control
    {
        private int state = 0; // 0 pending, 1 ok, 2 fail, 3 neutral (not applicable), 4 warn
        private string caption = "";
        private string code = "";
        private string valuePending = "";
        private string valueOk = "";
        private string valueFail = "";
        private string valueNeutral = "";
        private string valueWarn = "";
        private Font captionFont;
        private Font valueFont;
        private Font codeFont;

        public int State { get { return state; } set { state = value; Invalidate(); } }
        public string Caption { get { return caption; } set { caption = value ?? ""; Invalidate(); } }
        public string Code { get { return code; } set { code = value ?? ""; Invalidate(); } }
        public string ValuePending { get { return valuePending; } set { valuePending = value ?? ""; Invalidate(); } }
        public string ValueOk { get { return valueOk; } set { valueOk = value ?? ""; Invalidate(); } }
        public string ValueFail { get { return valueFail; } set { valueFail = value ?? ""; Invalidate(); } }
        public string ValueNeutral { get { return valueNeutral; } set { valueNeutral = value ?? ""; Invalidate(); } }
        public string ValueWarn { get { return valueWarn; } set { valueWarn = value ?? ""; Invalidate(); } }
        public Font CaptionFont { get { return captionFont; } set { captionFont = value; Invalidate(); } }
        public Font ValueFont { get { return valueFont; } set { valueFont = value; Invalidate(); } }
        public Font CodeFont { get { return codeFont; } set { codeFont = value; Invalidate(); } }

        public MetricChip()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Palette.Page;
            TabStop = false;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Gfx.Configure(g);
            g.Clear(Palette.Page);

            int pad = Gfx.Px(16);
            RectangleF rect = new RectangleF(0.5f, 0.5f, Width - 1f, Height - 1f);
            using (GraphicsPath path = Gfx.RoundRect(rect, Gfx.Pxf(12)))
            {
                using (SolidBrush b = new SolidBrush(Palette.Surface)) g.FillPath(b, path);
                using (Pen p = new Pen(Palette.Hairline, 1f)) g.DrawPath(p, path);
            }

            TextFormatFlags rtlRight = TextFormatFlags.Right | TextFormatFlags.RightToLeft | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
            TextFormatFlags ltrLeft = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;

            int top = Gfx.Px(12);
            int captionH = Gfx.Px(24);
            int codeW = Gfx.Px(48);
            // RTL: the code sits at the left padding, the caption is flush with the right padding.
            Rectangle capRect = new Rectangle(pad + codeW + Gfx.Px(8), top, Math.Max(Gfx.Px(20), Width - pad * 2 - codeW - Gfx.Px(8)), captionH);
            if (captionFont != null) TextRenderer.DrawText(g, caption, captionFont, capRect, Palette.TextSecondary, rtlRight);

            Rectangle codeRect = new Rectangle(pad, top, codeW, captionH);
            if (codeFont != null) TextRenderer.DrawText(g, code, codeFont, codeRect, Palette.TextMuted, ltrLeft);

            string valueText = valuePending;
            Color dot = Color.FromArgb(92, 107, 127);
            Color valueColor = Palette.TextMuted;
            if (state == 1)
            {
                valueText = valueOk;
                dot = Palette.Ok;
                valueColor = Palette.Ok;
            }
            else if (state == 2)
            {
                valueText = valueFail;
                dot = Palette.Fail;
                valueColor = Palette.Fail;
            }
            else if (state == 3)
            {
                valueText = valueNeutral;
                dot = Color.FromArgb(112, 124, 143);
                valueColor = Palette.TextSecondary;
            }
            else if (state == 4)
            {
                valueText = valueWarn;
                dot = Palette.Warn;
                valueColor = Palette.Warn;
            }

            int valueTop = Gfx.Px(48);
            int valueH = Gfx.Px(28);
            int dotSize = Gfx.Px(8);
            int dotX = Width - pad - dotSize;
            int dotY = valueTop + (valueH - dotSize) / 2;
            using (SolidBrush db = new SolidBrush(dot)) g.FillEllipse(db, dotX, dotY, dotSize, dotSize);

            Rectangle valRect = new Rectangle(pad, valueTop, Width - pad * 2 - dotSize - Gfx.Px(10), valueH);
            if (valueFont != null) TextRenderer.DrawText(g, valueText, valueFont, valRect, valueColor, rtlRight);
        }
    }

    public class StatusCard : Control
    {
        private int state = 0; // 0 info/idle, 1 ok, 2 warn, 3 error
        private string title = "";
        private string detail = "";
        private string badge = "";
        private int targetProgress = 0;
        private double displayedProgress = 0;
        private Timer timer;

        private Font titleFont;
        private Font detailFont;
        private Font badgeFont;
        private Font percentFont;

        public int State { get { return state; } set { state = value; Invalidate(); } }
        public string Title { get { return title; } set { title = value ?? ""; Invalidate(); } }
        public string Detail { get { return detail; } set { detail = value ?? ""; Invalidate(); } }
        public string Badge { get { return badge; } set { badge = value ?? ""; Invalidate(); } }
        public Font TitleFont { get { return titleFont; } set { titleFont = value; Invalidate(); } }
        public Font DetailFont { get { return detailFont; } set { detailFont = value; Invalidate(); } }
        public Font BadgeFont { get { return badgeFont; } set { badgeFont = value; Invalidate(); } }
        public Font PercentFont { get { return percentFont; } set { percentFont = value; Invalidate(); } }

        public int Progress
        {
            get { return targetProgress; }
            set
            {
                int v = value;
                if (v < 0) v = 0;
                if (v > 100) v = 100;
                if (targetProgress == v && Math.Abs(displayedProgress - v) < 0.01) return;
                bool snap = (v == 0 && targetProgress == 0) || !IsHandleCreated || !Visible;
                targetProgress = v;
                if (snap)
                {
                    displayedProgress = v;
                    Invalidate();
                }
                else
                {
                    EnsureTimer();
                }
            }
        }

        public StatusCard()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Palette.Page;
            TabStop = false;
        }

        private void EnsureTimer()
        {
            if (timer == null)
            {
                timer = new Timer();
                timer.Interval = 16;
                timer.Tick += TimerTick;
            }
            if (!timer.Enabled) timer.Start();
        }

        private void TimerTick(object sender, EventArgs e)
        {
            double diff = targetProgress - displayedProgress;
            if (Math.Abs(diff) < 0.4)
            {
                displayedProgress = targetProgress;
                timer.Stop();
            }
            else
            {
                displayedProgress += diff * 0.22;
            }
            Invalidate();
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            displayedProgress = targetProgress;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing && timer != null)
            {
                timer.Stop();
                timer.Dispose();
                timer = null;
            }
            base.Dispose(disposing);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Gfx.Configure(g);
            g.Clear(Palette.Page);

            float s = Gfx.Scale;
            Color sem = Gfx.StateColor(state);

            RectangleF card = new RectangleF(0.5f, 0.5f, Width - 1f, Height - 1f);
            using (GraphicsPath path = Gfx.RoundRect(card, 16f * s))
            {
                using (SolidBrush b = new SolidBrush(Palette.Card)) g.FillPath(b, path);
                using (Pen p = new Pen(Palette.Hairline, 1f)) g.DrawPath(p, path);
            }

            int padX = Gfx.Px(24);
            int top = Gfx.Px(20);
            int rowH = Gfx.Px(32);

            // Status indicator, right side of the first row: a quiet ring with a solid core.
            int ringSize = Gfx.Px(16);
            int dotSize = Gfx.Px(8);
            int ringX = Width - padX - ringSize;
            int ringY = top + (rowH - ringSize) / 2;
            using (Pen rp = new Pen(Gfx.Blend(sem, Palette.Card, 0.45), Gfx.Pxf(1.5f)))
            {
                g.DrawEllipse(rp, ringX, ringY, ringSize, ringSize);
            }
            using (SolidBrush db = new SolidBrush(sem))
            {
                g.FillEllipse(db, ringX + (ringSize - dotSize) / 2f, ringY + (ringSize - dotSize) / 2f, dotSize, dotSize);
            }
            TextFormatFlags rtlRow = TextFormatFlags.Right | TextFormatFlags.RightToLeft | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
            TextFormatFlags centered = TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.RightToLeft | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix;

            // Quiet status badge on the left side of the first row.
            int badgeReserve = 0;
            if (!string.IsNullOrEmpty(badge) && badgeFont != null)
            {
                Size bs = TextRenderer.MeasureText(g, badge, badgeFont, new Size(Gfx.Px(600), Gfx.Px(60)), TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
                int bw = bs.Width + Gfx.Px(24);
                int bh = Gfx.Px(28);
                RectangleF br = new RectangleF(padX, top + (rowH - bh) / 2f, bw, bh);
                using (GraphicsPath bp = Gfx.RoundRect(br, 8f * s))
                using (SolidBrush bb = new SolidBrush(Gfx.Blend(sem, Palette.Card, 0.13)))
                {
                    g.FillPath(bb, bp);
                }
                Rectangle btr = new Rectangle((int)br.X, (int)br.Y, (int)br.Width, (int)br.Height);
                TextRenderer.DrawText(g, badge, badgeFont, btr, sem, centered);
                badgeReserve = bw + Gfx.Px(12);
            }

            // Title.
            int titleLeft = padX + badgeReserve;
            int titleRight = ringX - Gfx.Px(12);
            Rectangle titleRect = new Rectangle(titleLeft, top, Math.Max(Gfx.Px(20), titleRight - titleLeft), rowH);
            if (titleFont != null) TextRenderer.DrawText(g, title, titleFont, titleRect, Palette.TextPrimary, rtlRow);

            // Detail, two lines at the standard window size.
            int detailTop = top + rowH + Gfx.Px(8);
            int barY = Height - Gfx.Px(26);
            int detailH = Math.Max(Gfx.Px(24), barY - Gfx.Px(12) - detailTop);
            if (detailFont != null && !string.IsNullOrEmpty(detail))
            {
                TextFormatFlags detailFlags = TextFormatFlags.Right | TextFormatFlags.RightToLeft | TextFormatFlags.WordBreak | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
                int textW = Width - padX * 2;
                Size measured = TextRenderer.MeasureText(g, detail, detailFont, new Size(textW, detailH), detailFlags);
                int usedH = Math.Min(detailH, measured.Height);
                int yOff = Math.Max(0, (detailH - usedH) / 2);
                Rectangle detailRect = new Rectangle(padX, detailTop + yOff, textW, Math.Max(Gfx.Px(18), usedH + Gfx.Px(2)));
                TextRenderer.DrawText(g, detail, detailFont, detailRect, Palette.TextSecondary, detailFlags);
            }

            // Progress track with the percentage on the left (RTL: bar fills from the right).
            int barH = Gfx.Px(6);
            int pctW = Gfx.Px(48);
            int barX = padX + pctW;
            int barW = Math.Max(Gfx.Px(20), Width - padX * 2 - pctW);
            RectangleF track = new RectangleF(barX, barY, barW, barH);
            using (GraphicsPath tp = Gfx.RoundRect(track, barH / 2f))
            using (SolidBrush tb = new SolidBrush(Palette.Track))
            {
                g.FillPath(tb, tp);
            }
            double val = Math.Max(0.0, Math.Min(100.0, displayedProgress));
            if (val > 0.01)
            {
                float w = (float)(barW * val / 100.0);
                if (w < barH) w = barH;
                if (w > barW) w = barW;
                RectangleF fill = new RectangleF(barX + barW - w, barY, w, barH);
                using (GraphicsPath fp = Gfx.RoundRect(fill, barH / 2f))
                using (SolidBrush fb = new SolidBrush(Palette.Accent))
                {
                    g.FillPath(fb, fp);
                }
            }
            Rectangle pctRect = new Rectangle(padX, barY - Gfx.Px(9), pctW - Gfx.Px(8), Gfx.Px(24));
            if (percentFont != null)
            {
                TextRenderer.DrawText(g, ((int)Math.Round(displayedProgress)) + "%", percentFont, pctRect, Palette.TextMuted, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
            }
        }
    }

    public class BrandBar : Control
    {
        private Font wordmarkFont;
        private Font subtitleFont;
        private Font monoFont;
        private Font privacyFont;
        private string subtitle = "";
        private string versionText = "";
        private string privacyText = "";

        public Font WordmarkFont { get { return wordmarkFont; } set { wordmarkFont = value; Invalidate(); } }
        public Font SubtitleFont { get { return subtitleFont; } set { subtitleFont = value; Invalidate(); } }
        public Font MonoFont { get { return monoFont; } set { monoFont = value; Invalidate(); } }
        public Font PrivacyFont { get { return privacyFont; } set { privacyFont = value; Invalidate(); } }
        public string Subtitle { get { return subtitle; } set { subtitle = value ?? ""; Invalidate(); } }
        public string VersionText { get { return versionText; } set { versionText = value ?? ""; Invalidate(); } }
        public string PrivacyText { get { return privacyText; } set { privacyText = value ?? ""; Invalidate(); } }

        public BrandBar()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Palette.Page;
            TabStop = false;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Gfx.Configure(g);
            g.Clear(Palette.Page);

            int padX = Gfx.Px(24);
            int markSize = Gfx.Px(48);
            int markX = Width - padX - markSize;
            int markY = (Height - markSize) / 2;

            // Hairline that anchors the brand row to the same edges as the cards below.
            using (Pen hp = new Pen(Palette.Hairline, 1f))
            {
                float hy = Height - Gfx.Pxf(1f);
                g.DrawLine(hp, padX, hy, Width - padX, hy);
            }

            RectangleF tile = new RectangleF(markX + 0.5f, markY + 0.5f, markSize - 1f, markSize - 1f);
            using (GraphicsPath tp = Gfx.RoundRect(tile, markSize * 0.24f))
            {
                using (SolidBrush b = new SolidBrush(Palette.Tile)) g.FillPath(b, tp);
                using (Pen bp = new Pen(Palette.HairlineStrong, 1f)) g.DrawPath(bp, tp);
            }

            // Logo mark: an "N" route with a bright node at the crossing (the "mend").
            float s = markSize;
            PointF p1 = new PointF(markX + 0.3125f * s, markY + 0.71875f * s);
            PointF p2 = new PointF(markX + 0.3125f * s, markY + 0.28125f * s);
            PointF p3 = new PointF(markX + 0.6875f * s, markY + 0.71875f * s);
            PointF p4 = new PointF(markX + 0.6875f * s, markY + 0.28125f * s);
            float strokeW = s * 0.115f;
            using (Pen route = new Pen(Palette.TextPrimary, strokeW))
            {
                route.StartCap = LineCap.Round;
                route.EndCap = LineCap.Round;
                route.LineJoin = LineJoin.Round;
                g.DrawLines(route, new PointF[] { p1, p2, p3, p4 });
            }
            float cx = markX + s * 0.5f;
            float cy = markY + s * 0.5f;
            float nodeR = s * 0.108f;
            using (SolidBrush nb = new SolidBrush(Palette.Accent)) g.FillEllipse(nb, cx - nodeR, cy - nodeR, nodeR * 2f, nodeR * 2f);
            using (Pen ring = new Pen(Palette.Tile, s * 0.045f)) g.DrawEllipse(ring, cx - nodeR, cy - nodeR, nodeR * 2f, nodeR * 2f);

            TextFormatFlags ltrRight = TextFormatFlags.Right | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix;
            TextFormatFlags rtlRight = TextFormatFlags.Right | TextFormatFlags.RightToLeft | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;

            int textRight = markX - Gfx.Px(14);
            int textWidth = Math.Min(Gfx.Px(420), Math.Max(Gfx.Px(120), textRight - padX - Gfx.Px(170)));
            Rectangle wordRect = new Rectangle(textRight - textWidth, Gfx.Px(12), textWidth, Gfx.Px(32));
            if (wordmarkFont != null) TextRenderer.DrawText(g, "Netmend", wordmarkFont, wordRect, Palette.TextPrimary, ltrRight);
            Rectangle subRect = new Rectangle(textRight - textWidth, Gfx.Px(44), textWidth, Gfx.Px(24));
            if (subtitleFont != null) TextRenderer.DrawText(g, subtitle, subtitleFont, subRect, Palette.TextSecondary, rtlRight);

            // Left cluster: version, then a quiet local-only privacy note.
            int midY = Height / 2;
            int x = padX;
            if (monoFont != null && !string.IsNullOrEmpty(versionText))
            {
                Size vs = TextRenderer.MeasureText(g, versionText, monoFont, new Size(Gfx.Px(240), Gfx.Px(40)), TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
                TextRenderer.DrawText(g, versionText, monoFont, new Point(x, midY - vs.Height / 2), Palette.TextMuted, TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
                x += vs.Width + Gfx.Px(18);
            }
            if (!string.IsNullOrEmpty(privacyText))
            {
                int dot = Gfx.Px(6);
                using (SolidBrush db = new SolidBrush(Palette.Ok)) g.FillEllipse(db, x, midY - dot / 2, dot, dot);
                x += dot + Gfx.Px(7);
                int avail = textRight - textWidth - Gfx.Px(16) - x;
                if (avail > Gfx.Px(60))
                {
                    Rectangle pr = new Rectangle(x, 0, avail, Height);
                    if (privacyFont != null) TextRenderer.DrawText(g, privacyText, privacyFont, pr, Palette.TextMuted, TextFormatFlags.Left | TextFormatFlags.RightToLeft | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
                }
            }
        }
    }

    public class LogView : Control
    {
        private class Block
        {
            public string Text;
            public Color Color;
            public int Y;
            public int Height;
        }

        private readonly List<string> lines = new List<string>();
        private readonly List<Block> blocks = new List<Block>();
        private Font textFont;
        private int scrollY = 0;
        private int contentHeight = 0;
        private bool stickToBottom = true;
        private bool dragging = false;
        private int dragStartMouseY = 0;
        private int dragStartScroll = 0;
        private bool scrollbarHot = false;

        public Font TextFont { get { return textFont; } set { textFont = value; Relayout(); Invalidate(); } }

        public LogView()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor | ControlStyles.Selectable, true);
            BackColor = Palette.Card;
            TabStop = true;
            Cursor = Cursors.Default;
        }

        private int PadX { get { return Gfx.Px(16); } }
        private int PadTop { get { return Gfx.Px(12); } }
        private int ScrollReserve { get { return Gfx.Px(24); } }
        private int ViewHeight { get { return Math.Max(0, Height - PadTop * 2); } }
        private int GeomMax { get { return Math.Max(0, contentHeight - ViewHeight); } }

        // Effective bottom position: snap to a whole line boundary so the top line is never cut in half.
        private int MaxScroll
        {
            get
            {
                int geom = GeomMax;
                if (geom <= 0 || blocks.Count == 0) return 0;
                int need = Math.Max(0, geom - PadTop);
                for (int i = 0; i < blocks.Count; i++)
                {
                    if (blocks[i].Y >= need) return blocks[i].Y;
                }
                return geom;
            }
        }

        private int SnapToBoundary(int value)
        {
            if (value <= 0 || blocks.Count == 0) return 0;
            int best = 0;
            int bestDist = Math.Abs(value);
            foreach (Block b in blocks)
            {
                int d = Math.Abs(b.Y - value);
                if (d < bestDist) { bestDist = d; best = b.Y; }
            }
            return best;
        }

        public void SetLines(string[] newLines)
        {
            int incoming = newLines == null ? 0 : newLines.Length;
            if (incoming == lines.Count)
            {
                bool same = true;
                for (int i = 0; i < incoming; i++)
                {
                    if ((newLines[i] ?? "") != lines[i]) { same = false; break; }
                }
                if (same) return;
            }
            bool follow = stickToBottom;
            lines.Clear();
            if (newLines != null)
            {
                foreach (string raw in newLines)
                {
                    if (raw == null) { lines.Add(""); continue; }
                    string[] parts = raw.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
                    foreach (string part in parts) lines.Add(part);
                }
            }
            stickToBottom = follow || lines.Count == 0;
            Relayout();
            scrollY = stickToBottom ? MaxScroll : ClampScroll(scrollY);
            Invalidate();
        }

        private int ClampScroll(int value)
        {
            if (value < 0) return 0;
            int max = MaxScroll;
            if (value >= max) return max;
            return SnapToBoundary(value);
        }

        private static Color LineColor(string line)
        {
            string t = (line ?? "").TrimStart();
            if (t.StartsWith("•")) return Palette.TextSecondary;
            if (t.StartsWith("نتیجهٔ") || t.StartsWith("شروع بررسی")) return Palette.TextPrimary;
            if (t.IndexOf("WARN", StringComparison.OrdinalIgnoreCase) >= 0
                || t.Contains("خطا") || t.Contains("ناموفق") || t.Contains("مشکل")
                || t.Contains("لغو شد") || t.Contains("برقرار نیست") || t.Contains("باقی‌مانده"))
            {
                return Palette.Warn;
            }
            return Palette.TextSecondary;
        }

        private void Relayout()
        {
            blocks.Clear();
            contentHeight = 0;
            if (textFont == null) return;
            int textW = Math.Max(Gfx.Px(40), Width - PadX * 2 - ScrollReserve);
            using (Graphics g = CreateGraphics())
            {
                Gfx.Configure(g);
                TextFormatFlags flags = TextFormatFlags.Right | TextFormatFlags.RightToLeft | TextFormatFlags.WordBreak | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
                int gap = Gfx.Px(6);
                int y = 0;
                foreach (string line in lines)
                {
                    string text = string.IsNullOrEmpty(line) ? " " : line;
                    Size measured = TextRenderer.MeasureText(g, text, textFont, new Size(textW, Gfx.Px(4000)), flags);
                    int h = Math.Max(Gfx.Px(20), measured.Height);
                    blocks.Add(new Block { Text = line, Color = LineColor(line), Y = y, Height = h + gap });
                    y += h + gap;
                }
                contentHeight = lines.Count == 0 ? 0 : y - gap + PadTop * 2;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            Relayout();
            if (stickToBottom) scrollY = MaxScroll;
        }

        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            Relayout();
            scrollY = stickToBottom ? MaxScroll : ClampScroll(scrollY);
            Invalidate();
        }

        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnMouseEnter(EventArgs e)
        {
            base.OnMouseEnter(e);
            if (CanFocus) Focus();
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            scrollbarHot = false;
            Invalidate();
            base.OnMouseLeave(e);
        }

        private void SetScroll(int value, bool userAction)
        {
            int max = MaxScroll;
            if (value >= max) value = max;
            else if (value <= 0) value = 0;
            else value = SnapToBoundary(value);
            scrollY = value;
            if (userAction) stickToBottom = (scrollY >= max);
            Invalidate();
        }

        private void SetRawScroll(int value)
        {
            int max = MaxScroll;
            if (value < 0) value = 0;
            if (value > max) value = max;
            scrollY = value;
            stickToBottom = (scrollY >= max);
            Invalidate();
        }

        private int ThumbHeight(int trackH)
        {
            int viewH = ViewHeight;
            if (contentHeight <= 0 || trackH <= 0) return trackH;
            int h = (int)Math.Round((double)trackH * viewH / Math.Max(1, contentHeight));
            int min = Math.Min(trackH, Gfx.Px(28));
            if (h < min) h = min;
            if (h > trackH) h = trackH;
            return h;
        }

        private int ThumbY(int trackH, int thumbH)
        {
            int max = MaxScroll;
            if (max <= 0) return PadTop;
            return PadTop + (int)Math.Round((double)(trackH - thumbH) * scrollY / max);
        }

        private Rectangle ScrollbarHitRect()
        {
            return new Rectangle(0, PadTop - Gfx.Px(4), Gfx.Px(28), Math.Max(1, ViewHeight + Gfx.Px(8)));
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            Focus();
            int max = MaxScroll;
            if (max <= 0) return;
            if (!ScrollbarHitRect().Contains(e.Location)) return;
            int trackH = ViewHeight;
            int thumbH = ThumbHeight(trackH);
            int thumbY = ThumbY(trackH, thumbH);
            if (e.Y >= thumbY && e.Y <= thumbY + thumbH)
            {
                dragging = true;
                dragStartMouseY = e.Y;
                dragStartScroll = scrollY;
                Capture = true;
            }
            else
            {
                int span = Math.Max(1, trackH - thumbH);
                double ratio = (double)(e.Y - PadTop - thumbH / 2) / span;
                SetScroll((int)Math.Round(ratio * max), true);
            }
            Invalidate();
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            bool hot = MaxScroll > 0 && ScrollbarHitRect().Contains(e.Location);
            if (hot != scrollbarHot) { scrollbarHot = hot; Invalidate(); }
            if (dragging)
            {
                int trackH = ViewHeight;
                int thumbH = ThumbHeight(trackH);
                int span = Math.Max(1, trackH - thumbH);
                int max = MaxScroll;
                int delta = e.Y - dragStartMouseY;
                int next = dragStartScroll + (int)Math.Round((double)delta * max / span);
                SetRawScroll(next);
            }
        }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            if (dragging)
            {
                dragging = false;
                Capture = false;
                SetScroll(scrollY, true);
            }
            base.OnMouseUp(e);
        }

        protected override void OnMouseWheel(MouseEventArgs e)
        {
            base.OnMouseWheel(e);
            if (MaxScroll <= 0) return;
            int linesPerNotch = SystemInformation.MouseWheelScrollLines;
            int step = Gfx.Px(24) * (linesPerNotch > 0 ? linesPerNotch : 1);
            if (linesPerNotch < 0) step = Math.Max(Gfx.Px(48), ViewHeight * 2 / 3);
            int notches = e.Delta / 120;
            if (notches == 0) notches = e.Delta > 0 ? 1 : -1;
            SetScroll(scrollY - notches * step, true);
        }

        private void CopyAll()
        {
            try
            {
                if (lines.Count > 0) Clipboard.SetText(string.Join("\r\n", lines.ToArray()));
            }
            catch { }
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            base.OnKeyDown(e);
            if (e.Control && e.KeyCode == Keys.C)
            {
                CopyAll();
                e.Handled = true;
                e.SuppressKeyPress = true;
                return;
            }
            if (e.Control && e.KeyCode == Keys.A) { e.Handled = true; e.SuppressKeyPress = true; return; }
            int page = Math.Max(Gfx.Px(48), (int)(ViewHeight * 0.85));
            int step = Gfx.Px(24);
            if (e.KeyCode == Keys.PageUp) { SetScroll(scrollY - page, true); e.Handled = true; }
            else if (e.KeyCode == Keys.PageDown) { SetScroll(scrollY + page, true); e.Handled = true; }
            else if (e.KeyCode == Keys.Up) { SetScroll(scrollY - step, true); e.Handled = true; }
            else if (e.KeyCode == Keys.Down) { SetScroll(scrollY + step, true); e.Handled = true; }
            else if (e.KeyCode == Keys.Home) { SetScroll(0, true); e.Handled = true; }
            else if (e.KeyCode == Keys.End) { SetScroll(MaxScroll, true); e.Handled = true; }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Gfx.Configure(g);
            g.Clear(Palette.Card);

            float s = Gfx.Scale;
            // The terminal well is nearly square (6px) inside the 16px card; corners step down, never up.
            RectangleF box = new RectangleF(0.5f, 0.5f, Width - 1f, Height - 1f);
            using (GraphicsPath path = Gfx.RoundRect(box, 6f * s))
            {
                using (SolidBrush b = new SolidBrush(Palette.LogBg)) g.FillPath(b, path);
                Color border = (Focused && ShowFocusCues) ? Palette.AccentSoft : Palette.Hairline;
                using (Pen p = new Pen(border, 1f)) g.DrawPath(p, path);
            }

            int padX = PadX;
            int padTop = PadTop;
            int reserve = ScrollReserve;
            int viewH = ViewHeight;
            if (viewH <= 0) return;
            int textW = Math.Max(Gfx.Px(40), Width - padX * 2 - reserve);
            int textX = padX + reserve;
            TextFormatFlags flags = TextFormatFlags.Right | TextFormatFlags.RightToLeft | TextFormatFlags.WordBreak | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;

            if (blocks.Count == 0)
            {
                if (textFont != null)
                {
                    Rectangle er = new Rectangle(textX, padTop, textW, viewH);
                    TextRenderer.DrawText(g, "گزارشی برای نمایش وجود ندارد.", textFont, er, Palette.TextMuted, flags);
                }
                return;
            }

            GraphicsState state = g.Save();
            g.SetClip(new Rectangle(textX - Gfx.Px(2), padTop, textW + Gfx.Px(2), viewH));
            foreach (Block block in blocks)
            {
                int y = padTop + block.Y - scrollY;
                if (y + block.Height < padTop - Gfx.Px(8)) continue;
                if (y > padTop + viewH + Gfx.Px(8)) break;
                Rectangle r = new Rectangle(textX, y, textW, block.Height + Gfx.Px(4));
                TextRenderer.DrawText(g, block.Text, textFont, r, block.Color, flags);
            }
            g.Restore(state);

            // Slim custom scrollbar on the left side (RTL reading direction).
            int max = MaxScroll;
            if (max > 0)
            {
                int trackH = viewH;
                int thumbH = ThumbHeight(trackH);
                int thumbY = ThumbY(trackH, thumbH);
                int sbW = Gfx.Px(4);
                int sbX = Gfx.Px(8);
                RectangleF track = new RectangleF(sbX, padTop, sbW, trackH);
                using (GraphicsPath tp = Gfx.RoundRect(track, sbW / 2f))
                using (SolidBrush tb = new SolidBrush(Color.FromArgb(19, 28, 39)))
                {
                    g.FillPath(tb, tp);
                }
                Color thumbColor = (dragging || scrollbarHot) ? Palette.Accent : Color.FromArgb(72, 90, 112);
                RectangleF thumb = new RectangleF(sbX, thumbY, sbW, thumbH);
                using (GraphicsPath thp = Gfx.RoundRect(thumb, sbW / 2f))
                using (SolidBrush thb = new SolidBrush(thumbColor))
                {
                    g.FillPath(thb, thp);
                }
            }
        }
    }

    public static class Native
    {
        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        public static void EnableDpiAwareness()
        {
            try { SetProcessDPIAware(); } catch { }
        }

        public static void StyleWindow(IntPtr hwnd)
        {
            try { int dark = 1; DwmSetWindowAttribute(hwnd, 20, ref dark, 4); } catch { }
            try { int round = 2; DwmSetWindowAttribute(hwnd, 33, ref round, 4); } catch { }
            // Blend the Windows 11 caption with the page; unsupported attributes are ignored on Windows 10.
            try { int caption = 0x00140E0A; DwmSetWindowAttribute(hwnd, 35, ref caption, 4); } catch { }
            try { int captionText = 0x00F5F0EE; DwmSetWindowAttribute(hwnd, 36, ref captionText, 4); } catch { }
            try { int border = 0x00261E0A; DwmSetWindowAttribute(hwnd, 34, ref border, 4); } catch { }
        }
    }
}
