using GitX.Client;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using Windows.UI;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    public sealed record FileItem(Change Value, string Group)
    {
        public string Label => Value.Label;
        public string Code => Value.Code.ToString();
        public string State => ListName(Group) + "   ·   " + Status;
        private string Status => Value.Conflict ? T("冲突", "Conflict") : Value.Staged ? T("已暂存", "Staged")
            : Value.Code == '?' ? T("未跟踪", "Untracked") : T("未暂存", "Unstaged");
    }

    public sealed record LogItem(Commit Value, double LaneSpacing)
    {
        public string Subject => Value.Subject;
        public string Detail => $"{Value.ShortHash}   {Value.Author}   {DateLabel(Value.Timestamp)}";
        private static string DateLabel(long timestamp) =>
            timestamp is >= -62135596800 and <= 253402300799
                ? DateTimeOffset.FromUnixTimeSeconds(timestamp).ToLocalTime().ToString("d") : "";
    }

    public sealed record LineItem(DiffLine Value)
    {
        private static readonly Brush Added = new SolidColorBrush(Color.FromArgb(42, 40, 185, 110));
        private static readonly Brush Removed = new SolidColorBrush(Color.FromArgb(42, 230, 78, 86));
        private static readonly Brush Header = new SolidColorBrush(Color.FromArgb(35, 70, 128, 234));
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

    private static readonly Color[] Palette =
    [
        Color.FromArgb(255, 69, 132, 235), Color.FromArgb(255, 23, 172, 126),
        Color.FromArgb(255, 171, 112, 230), Color.FromArgb(255, 223, 139, 41),
        Color.FromArgb(255, 215, 87, 130), Color.FromArgb(255, 56, 165, 196),
        Color.FromArgb(255, 104, 162, 50), Color.FromArgb(255, 210, 99, 63)
    ];

    private void GraphChanged(FrameworkElement sender, DataContextChangedEventArgs args)
    {
        var canvas = (Canvas)sender;
        canvas.Children.Clear();
        if (args.NewValue is not LogItem item) return;
        var row = item.Value;
        double X(int lane) => 7 + lane * item.LaneSpacing;
        SolidColorBrush Ink(int index) => new(Palette[index % Palette.Length]);
        canvas.Width = X(row.Lane) + 9;
        void Draw(Edge edge, double y1, double y2)
        {
            canvas.Width = Math.Max(canvas.Width, X(Math.Max(edge.From, edge.To)) + 9);
            canvas.Children.Add(new Line
            {
                X1 = X(edge.From), Y1 = y1, X2 = X(edge.To), Y2 = y2,
                Stroke = Ink(edge.Color), StrokeThickness = 2
            });
        }
        if (item.LaneSpacing > 0)
        {
            foreach (var e in row.Through) Draw(e, 0, 54);
            foreach (var e in row.Incoming) Draw(e, 0, 27);
            foreach (var e in row.Outgoing) Draw(e, 27, 54);
        }
        var dot = new Ellipse { Width = 10, Height = 10, Fill = Ink(row.Color) };
        Canvas.SetLeft(dot, X(row.Lane) - 5);
        Canvas.SetTop(dot, 22);
        canvas.Children.Add(dot);
    }
}
