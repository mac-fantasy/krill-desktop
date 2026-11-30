using System.Runtime.InteropServices;
using System.Windows.Interop;
using System.Windows.Threading;

namespace Krill.Desktop.Services;

// WPF's Topmost property can remain true after the native window loses its Z order.
// Reassert HWND_TOPMOST without toggling the binding, moving the orb, or taking focus.
internal sealed class OrbTopmostGuard : IDisposable
{
    private readonly Window _window;
    private readonly HwndSource _source;
    private readonly DispatcherTimer _timer;
    private readonly bool _sessionRegistered;
    private bool _disposed;

    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(nint hwnd, nint after, int x, int y, int cx, int cy, uint flags);
    [DllImport("wtsapi32.dll")]
    private static extern bool WTSRegisterSessionNotification(nint hwnd, uint flags);
    [DllImport("wtsapi32.dll")]
    private static extern bool WTSUnRegisterSessionNotification(nint hwnd);

    internal OrbTopmostGuard(Window window)
    {
        _window = window;
        _source = HwndSource.FromHwnd(new WindowInteropHelper(window).Handle)!;
        _source.AddHook(WindowMessage);
        _sessionRegistered = WTSRegisterSessionNotification(_source.Handle, 0); // This session only.
        _timer = new DispatcherTimer(TimeSpan.FromSeconds(2), DispatcherPriority.Background,
            (_, _) => Restore(), window.Dispatcher);
        window.IsVisibleChanged += VisibilityChanged;
        UpdateTimer();
    }

    private nint WindowMessage(nint hwnd, int message, nint wParam, nint lParam, ref bool handled)
    {
        var resumed = message == 0x0218 && (wParam.ToInt64() is 6 or 7 or 18); // WM_POWERBROADCAST
        var unlocked = message == 0x02B1 && (wParam.ToInt64() is 1 or 3 or 8); // WM_WTSSESSION_CHANGE
        if (resumed || unlocked || message == 0x007E) // WM_DISPLAYCHANGE
            _window.Dispatcher.BeginInvoke(DispatcherPriority.Background, new Action(Restore));
        return 0;
    }

    private void VisibilityChanged(object sender, DependencyPropertyChangedEventArgs e) => UpdateTimer();

    private void UpdateTimer()
    {
        if (_window.IsVisible) { Restore(); _timer.Start(); }
        else _timer.Stop();
    }

    private void Restore()
    {
        if (_disposed || !_window.IsVisible || !_window.Topmost) return;
        const uint flags = 0x0001 | 0x0002 | 0x0010 | 0x0200; // NOSIZE | NOMOVE | NOACTIVATE | NOOWNERZORDER
        SetWindowPos(_source.Handle, new nint(-1), 0, 0, 0, 0, flags);
    }

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;
        _timer.Stop();
        _window.IsVisibleChanged -= VisibilityChanged;
        _source.RemoveHook(WindowMessage);
        if (_sessionRegistered) WTSUnRegisterSessionNotification(_source.Handle);
    }
}
