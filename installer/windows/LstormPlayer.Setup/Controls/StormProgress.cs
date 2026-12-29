using System;
using System.Collections.Generic;
using System.Globalization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using Avalonia.Threading;

namespace LstormPlayer.Setup.Controls;

public enum StormProgressState
{
    Idle,
    Working,
    Success,
    Error
}

/// <summary>
/// 自绘进度条：细线轨道 + 品牌蓝青渐变光带（#2EA8FF → #00D8FF）+ 流动能量虚线 + 彗星头光点 + 阶段节点。
/// 配色全部取自 LstormPlayer「经典蓝」皮肤令牌，与主程序视觉保持一致。
/// </summary>
public sealed class StormProgress : Control
{
    public static readonly StyledProperty<double> ProgressProperty =
        AvaloniaProperty.Register<StormProgress, double>(nameof(Progress));

    public static readonly StyledProperty<int> StepIndexProperty =
        AvaloniaProperty.Register<StormProgress, int>(nameof(StepIndex));

    public static readonly StyledProperty<StormProgressState> StateProperty =
        AvaloniaProperty.Register<StormProgress, StormProgressState>(nameof(State));

    public static readonly StyledProperty<IReadOnlyList<string>?> LabelsProperty =
        AvaloniaProperty.Register<StormProgress, IReadOnlyList<string>?>(nameof(Labels));

    private static readonly IReadOnlyList<string> DefaultLabels = new[] { "准备", "复制文件", "写入集成", "完成" };

    // LstormPlayer 主题令牌（lib/core/theme.dart → StormPalette.classicBlue）
    private static readonly Color Accent = Color.Parse("#2EA8FF");
    private static readonly Color AccentAlt = Color.Parse("#00D8FF");
    private static readonly Color DeepBlue = Color.Parse("#1D74E0");
    private static readonly Color Ice = Color.Parse("#E8FBFF");
    private static readonly Color Danger = Color.Parse("#FF5C63");
    private static readonly Color Coral = Color.Parse("#FF9A7A");
    private static readonly Color Ink = Color.Parse("#07101C");
    private static readonly Color TextActive = Color.Parse("#F1F6FF");
    private static readonly Color TextIdle = Color.Parse("#5F7291");

    private readonly DispatcherTimer _timer;
    private double _t;
    private bool _attached;

    static StormProgress()
    {
        AffectsRender<StormProgress>(ProgressProperty, StepIndexProperty, StateProperty, LabelsProperty);
    }

    public StormProgress()
    {
        Focusable = false;
        IsHitTestVisible = false;
        _timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(33) };
        _timer.Tick += (_, _) =>
        {
            _t += 0.033;
            InvalidateVisual();
        };
    }

    public double Progress
    {
        get => GetValue(ProgressProperty);
        set => SetValue(ProgressProperty, value);
    }

    public int StepIndex
    {
        get => GetValue(StepIndexProperty);
        set => SetValue(StepIndexProperty, value);
    }

    public StormProgressState State
    {
        get => GetValue(StateProperty);
        set => SetValue(StateProperty, value);
    }

    public IReadOnlyList<string>? Labels
    {
        get => GetValue(LabelsProperty);
        set => SetValue(LabelsProperty, value);
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        _attached = true;
        _timer.Start();
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        _attached = false;
        _timer.Stop();
        base.OnDetachedFromVisualTree(e);
    }

    public override void Render(DrawingContext context)
    {
        base.Render(context);

        double w = Bounds.Width;
        double h = Bounds.Height;
        if (w < 60 || h < 40)
            return;

        var labels = Labels is { Count: 4 } l ? l : DefaultLabels;
        var state = State;
        double raw = state == StormProgressState.Success ? 1.0 : Math.Clamp(Progress, 0, 1);
        if (!_attached)
            _t = 0.35; // 静态渲染时也有一个确定的姿态

        double x0 = 12;
        double x1 = w - 12;
        double span = x1 - x0;
        double lineY = 24;
        const double trackH = 4;

        Color c1 = state == StormProgressState.Error ? Danger : DeepBlue;
        Color c2 = state == StormProgressState.Error ? Coral : Accent;
        Color c3 = state == StormProgressState.Error ? Danger : AccentAlt;
        Color accent = state == StormProgressState.Error ? Danger : AccentAlt;

        // ── 背景轨道：surfaceAlt #1A2A44 细线 + 顶部极淡高光 ──
        var trackRect = new Rect(x0, lineY - trackH / 2, span, trackH);
        context.DrawRectangle(new SolidColorBrush(Color.Parse("#1A2A44")), null, trackRect, trackH / 2, trackH / 2);
        using (context.PushClip(new RoundedRect(trackRect, trackH / 2)))
        {
            context.DrawRectangle(new SolidColorBrush(Color.Parse("#FFFFFF"), 0.045), null, new Rect(x0, lineY - trackH / 2, span, 1));

            double activeW = span * raw;
            if (raw <= 0.0008)
            {
                // 待机：一段柔光在轨道上来回巡游
                DrawTrackSweep(context, x0, lineY, span, trackH, 110, 520, 0.5);
            }
            else
            {
                // ── 已完成的品牌渐变光带 ──
                var activeRect = new Rect(x0, lineY - trackH / 2, activeW, trackH);

                var glow = new LinearGradientBrush
                {
                    StartPoint = new RelativePoint(x0, 0, RelativeUnit.Absolute),
                    EndPoint = new RelativePoint(x0 + Math.Max(activeW, 1), 0, RelativeUnit.Absolute)
                };
                glow.GradientStops.Add(new GradientStop(c1, 0));
                glow.GradientStops.Add(new GradientStop(c2, 0.55));
                glow.GradientStops.Add(new GradientStop(c3, 1));

                var haloBrush = new LinearGradientBrush
                {
                    StartPoint = new RelativePoint(x0, 0, RelativeUnit.Absolute),
                    EndPoint = new RelativePoint(x0 + Math.Max(activeW, 1), 0, RelativeUnit.Absolute)
                };
                haloBrush.GradientStops.Add(new GradientStop(c1, 0));
                haloBrush.GradientStops.Add(new GradientStop(c2, 0.55));
                haloBrush.GradientStops.Add(new GradientStop(c3, 1));

                // 上下两层不同高度的半透明光晕，做出光带的扩散感（不用模糊，性能稳定）
                using (context.PushOpacity(0.10))
                    context.DrawRectangle(haloBrush, null, new Rect(x0, lineY - 7, activeW, 14), 7, 7);
                using (context.PushOpacity(0.20))
                    context.DrawRectangle(glow, null, new Rect(x0, lineY - 4, activeW, 8), 4, 4);

                context.DrawRectangle(glow, null, activeRect, trackH / 2, trackH / 2);

                // 光带顶部 1px 高光，增加立体线条感
                using (context.PushClip(new RoundedRect(activeRect, trackH / 2)))
                {
                    context.DrawRectangle(new SolidColorBrush(Color.Parse("#FFFFFF"), 0.30), null, new Rect(x0, lineY - trackH / 2, activeW, 1));

                    if (state == StormProgressState.Working)
                    {
                        // ── 流动能量虚线：比进度带更亮的细段以固定节拍向前流动 ──
                        double spacing = 74;
                        double dashW = 26;
                        double offset = (_t * 120) % spacing;
                        using (context.PushClip(new RoundedRect(new Rect(x0, lineY - 4, Math.Max(activeW - 2, 0), 8), 4)))
                        {
                            var dashBrush = new SolidColorBrush(Color.Parse("#FFFFFF"), 0.46);
                            for (double dx = -dashW + offset; dx < activeW; dx += spacing)
                            {
                                if (dx + dashW <= 0)
                                    continue;
                                double sx = x0 + Math.Max(dx, 0);
                                double sw = Math.Min(dx + dashW, activeW) - Math.Max(dx, 0);
                                if (sw <= 0)
                                    continue;
                                context.DrawRectangle(dashBrush, null, new Rect(sx, lineY - 1, sw, 2), 1, 1);
                            }
                        }
                    }
                    else if (state == StormProgressState.Success)
                    {
                        // 完成态：一道白色扫光周期性掠过整条光带
                        DrawTrackSweep(context, x0, lineY, activeW, 8, 150, 1500, 0.55);
                    }
                }

                // ── 彗星头光点 ──
                double tipX = x0 + activeW;
                if (state == StormProgressState.Working)
                {
                    double pulse = 0.82 + 0.18 * Math.Sin(_t * 6.2);
                    context.DrawEllipse(new SolidColorBrush(accent, 0.09), null, new Point(tipX, lineY), 19 * pulse, 19 * pulse);
                    context.DrawEllipse(new SolidColorBrush(accent, 0.18), null, new Point(tipX, lineY), 10.5 * pulse, 10.5 * pulse);
                    context.DrawEllipse(null, new Pen(new SolidColorBrush(accent, 0.55), 1.2), new Point(tipX, lineY), 6.4 * pulse, 6.4 * pulse);
                    context.DrawEllipse(new SolidColorBrush(Ice), null, new Point(tipX, lineY), 3.4, 3.4);
                }
                else if (state == StormProgressState.Success)
                {
                    context.DrawEllipse(new SolidColorBrush(accent, 0.10), null, new Point(tipX, lineY), 17, 17);
                    context.DrawEllipse(new SolidColorBrush(accent, 0.22), null, new Point(tipX, lineY), 9, 9);
                    context.DrawEllipse(new SolidColorBrush(Ice), null, new Point(tipX, lineY), 3.6, 3.6);
                }
                else if (state == StormProgressState.Error)
                {
                    context.DrawEllipse(new SolidColorBrush(Danger, 0.12), null, new Point(tipX, lineY), 16, 16);
                    context.DrawEllipse(new SolidColorBrush(Danger, 0.28), null, new Point(tipX, lineY), 8.5, 8.5);
                    context.DrawEllipse(new SolidColorBrush(Color.Parse("#FFF1F2")), null, new Point(tipX, lineY), 3.4, 3.4);
                }
            }
        }

        // ── 四个阶段节点与标签 ──
        int current = state == StormProgressState.Success ? 4 : Math.Clamp(StepIndex, 0, 3);
        var labelTypeface = new Typeface("Microsoft YaHei UI, Segoe UI, sans-serif", FontStyle.Normal, FontWeight.Normal);
        var labelTypefaceStrong = new Typeface("Microsoft YaHei UI, Segoe UI, sans-serif", FontStyle.Normal, FontWeight.SemiBold);
        var culture = CultureInfo.GetCultureInfo("zh-CN");

        for (int i = 0; i < 4; i++)
        {
            double nx = x0 + span * i / 3.0;
            bool done = i < current;
            bool active = i == current && state != StormProgressState.Success;
            bool isErrorNode = active && state == StormProgressState.Error;

            if (active)
            {
                var glowColor = isErrorNode ? Danger : accent;
                context.DrawEllipse(new SolidColorBrush(glowColor, 0.16), null, new Point(nx, lineY), 12, 12);
            }

            double r = active ? 6.6 : 5.2;
            if (done)
            {
                context.DrawEllipse(new SolidColorBrush(accent, 0.95), null, new Point(nx, lineY), r, r);
                context.DrawEllipse(new SolidColorBrush(Ink), null, new Point(nx, lineY), 2.2, 2.2);
            }
            else if (active)
            {
                var ring = isErrorNode ? Danger : accent;
                context.DrawEllipse(new SolidColorBrush(Ice), new Pen(new SolidColorBrush(ring, 0.95), 1.8), new Point(nx, lineY), r, r);
                context.DrawEllipse(new SolidColorBrush(ring), null, new Point(nx, lineY), 2.4, 2.4);
            }
            else
            {
                context.DrawEllipse(new SolidColorBrush(Color.Parse("#0D1829")), new Pen(new SolidColorBrush(Color.Parse("#1E3050")), 1.25), new Point(nx, lineY), r, r);
            }

            string text = i < labels.Count ? labels[i] : string.Empty;
            if (text.Length == 0)
                continue;

            bool emphasized = done || active;
            var color = isErrorNode ? Danger : (emphasized ? TextActive : TextIdle);
            var ft = new FormattedText(
                text,
                culture,
                FlowDirection.LeftToRight,
                emphasized && active ? labelTypefaceStrong : labelTypeface,
                12,
                new SolidColorBrush(color));

            double tx;
            if (i == 0)
                tx = x0;
            else if (i == 3)
                tx = x1 - ft.Width;
            else
                tx = nx - ft.Width / 2;
            tx = Math.Clamp(tx, 0, Math.Max(0, w - ft.Width));
            context.DrawText(ft, new Point(tx, lineY + 20));
        }
    }

    private void DrawTrackSweep(DrawingContext context, double x, double lineY, double trackW, double trackH, double sweepW, double periodMs, double peakAlpha)
    {
        if (trackW <= 2)
            return;

        // 用固定相位而不是计时器，保证同一帧里静态渲染也成立
        double period = Math.Max(1, periodMs) / 1000.0;
        double phase = (_t % period) / period;
        double sx = x - sweepW + (trackW + sweepW) * phase;

        var sweep = new LinearGradientBrush
        {
            StartPoint = new RelativePoint(sx, 0, RelativeUnit.Absolute),
            EndPoint = new RelativePoint(sx + sweepW, 0, RelativeUnit.Absolute)
        };
        sweep.GradientStops.Add(new GradientStop(Color.Parse("#00FFFFFF"), 0));
        sweep.GradientStops.Add(new GradientStop(Color.FromArgb((byte)Math.Round(peakAlpha * 255), 255, 255, 255), 0.5));
        sweep.GradientStops.Add(new GradientStop(Color.Parse("#00FFFFFF"), 1));

        context.DrawRectangle(sweep, null, new Rect(sx, lineY - trackH / 2, sweepW, trackH), trackH / 2, trackH / 2);
    }
}