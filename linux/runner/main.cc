#include <glib.h>

#include "my_application.h"

int main(int argc, char** argv) {
  // Force GTK onto X11/XWayland unless the user explicitly chose a backend.
  //
  // Flutter 3.50's Linux embedder spins the raster thread at ~35% CPU
  // forever on a native Wayland surface (verified with a stock `flutter
  // create` app: 133 raster-thread ticks over 4s under Wayland vs 0 under
  // X11). The Dart UI thread stays idle, so it is the embedder presenting
  // frames — not application rebuilds. XWayland is always available in a
  // GNOME Wayland session, so defaulting to it removes the regression while
  // leaving an override escape hatch for anyone who wants native
  // Wayland later.
  if (g_getenv("GDK_BACKEND") == nullptr) {
    g_setenv("GDK_BACKEND", "x11", FALSE);
  }

  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
