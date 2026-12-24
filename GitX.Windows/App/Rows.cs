using GitX.Client;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using Windows.UI;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    public sealed record FileItem(Change Value, string Group, bool Dark = false)
    {
        public string Label => Value.Label;
        public string Code => Value.Code.ToString();
        public string State => ListName(Group) + "   ·   " + Status;
        public Brush BadgeFg => GitXPalette.ChangeBrush(Value.Code, Dark);
        public Brush BadgeBg => GitXPalette.ChangeSoftBrush(Value.Code, Dark);
        private string Status => Value.Conflict ? T("冲突", "Conflict") : Value.Staged ? T("已暂存", "Staged")
            : Value.Code == '?' ? T("未跟踪", "Untracked") : T("未暂存", "Unstaged");
    }

    public sealed record LogItem(Commit Value, double LaneSpacing)
    {
        public string Subject => Value.Subject;
        public string ShortHash => Value.ShortHash;
        public string Author => Value.Author;
        public string RelativeTime => FormatRelative(Value.Timestamp);
        public string Detail => $"{Value.ShortHash}   {Value.Author}   {RelativeTime}";

        private static string FormatRelative(long timestamp)
        {
            if (timestamp is < -62135596800 or > 253402300799) return "";
            var dt = DateTimeOffset.FromUnixTimeSeconds(timestamp).ToLocalTime();
            var span = DateTimeOffset.Now - dt;
            if (span.TotalMinutes < 1) return T("刚刚", "now");
            if (span.TotalHours < 1) return T($"{(int)span.TotalMinutes}分钟前", $"{(int)span.TotalMinutes}m ago");
            if (span.TotalDays < 1) return T($"{(int)span.TotalHours}小时前", $"{(int)span.TotalHours}h ago");
            if (span.TotalDays < 30) return T($"{(int)span.TotalDays}天前", $"{(int)span.TotalDays}d ago");
            return dt.ToString("yyyy-MM-dd");
        }
    }

    public sealed record LineItem(DiffLine Value)
    {
        private static readonly Brush Added = new SolidColorBrush(Color.FromArgb(44, 16, 185, 129));
        private static readonly Brush Removed = new SolidColorBrush(Color.FromArgb(44, 239, 68, 68));
        private static readonly Brush Header = new SolidColorBrush(Color.FromArgb(30, 59, 130, 246));
        public Brush? Fill => Value.Kind switch
        {
            "addition" => Added, "deletion" => Removed, "hunk" or "file" => Header, _ => null
        };
        public string Text => Value.Kind switch
        {
            "truncated" => T("仅显示前 6000 行", "Showing the first 6,000 lines"),
            "addition" => $"      {Value.New,5}  + {Value.Text}",
            "deletion" => $"{Value.Old,5}        − {Value.Text}",
            "context" => $"{Value.Old,5} {Value.New,5}    {Value.Text}",
            _ => Value.Text
        };
    }

    private void GraphChanged(FrameworkElement sender, DataContextChangedEventArgs args)
    {
        var canvas = (Canvas)sender;
        canvas.Children.Clear();
        if (args.NewValue is not LogItem item) return;
        var row = item.Value;
        double midY = 18;
        double fullH = 36;
        double X(int lane) => 10 + lane * item.LaneSpacing;
        SolidColorBrush Ink(int index) => new(GitXPalette.GraphColors[Math.Abs(index) % GitXPalette.GraphColors.Length]);
        void Draw(Edge edge, double y1, double y2)
        {
            canvas.Children.Add(new Line
            {
                X1 = X(edge.From), Y1 = y1, X2 = X(edge.To), Y2 = y2,
                Stroke = Ink(edge.Color), StrokeThickness = 2
            });
        }
        if (item.LaneSpacing > 0)
        {
            foreach (var e in row.Through) Draw(e, 0, fullH);
            foreach (var e in row.Incoming) Draw(e, 0, midY);
            foreach (var e in row.Outgoing) Draw(e, midY, fullH);
        }
        var dot = new Ellipse { Width = 9, Height = 9, Fill = Ink(row.Color) };
        Canvas.SetLeft(dot, X(row.Lane) - 4.5);
        Canvas.SetTop(dot, midY - 4.5);
        canvas.Children.Add(dot);
    }
}
