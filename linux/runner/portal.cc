#include "portal.h"

#include <gio/gio.h>

#include <functional>
#include <string>

namespace {

constexpr char kBus[] = "org.freedesktop.portal.Desktop";
constexpr char kPath[] = "/org/freedesktop/portal/desktop";
constexpr char kRemote[] = "org.freedesktop.portal.RemoteDesktop";

FlMethodChannel* channel = nullptr;
GDBusConnection* bus = nullptr;
std::string session;
bool ready = false;
bool asking = false;
uint32_t stream = 0;
double width = 1, height = 1;
int counter = 0;

using Answer = std::function<void(uint32_t, GVariant*)>;

// Lets the desktop remember the answer until the next time.
std::string token_file() {
  g_autofree gchar* f = g_build_filename(g_get_user_data_dir(), "com.ingun.desk", "portal-token", nullptr);
  return f;
}

struct Waiting {
  Answer answer;
  guint id;
};

void on_response(GDBusConnection*, const gchar*, const gchar*, const gchar*, const gchar*, GVariant* args, gpointer data) {
  auto* w = static_cast<Waiting*>(data);
  uint32_t code = 2;
  g_autoptr(GVariant) results = nullptr;
  g_variant_get(args, "(u@a{sv})", &code, &results);
  Answer answer = w->answer;
  g_dbus_connection_signal_unsubscribe(bus, w->id);
  answer(code, results);
}

// Calls a method that answers later with a signal. |options| gets the token
// that names the answer.
void request(const char* interface, const char* method, const std::function<GVariant*(GVariantBuilder*)>& args, Answer answer) {
  std::string token = "ingun" + std::to_string(++counter);
  std::string name = g_dbus_connection_get_unique_name(bus) + 1;
  for (char& c : name) {
    if (c == '.') c = '_';
  }
  std::string path = std::string(kPath) + "/request/" + name + "/" + token;
  auto* w = new Waiting{answer, 0};
  w->id = g_dbus_connection_signal_subscribe(bus, kBus, "org.freedesktop.portal.Request", "Response", path.c_str(), nullptr,
                                             G_DBUS_SIGNAL_FLAGS_NONE, on_response, w, [](gpointer d) { delete static_cast<Waiting*>(d); });
  GVariantBuilder options;
  g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
  g_variant_builder_add(&options, "{sv}", "handle_token", g_variant_new_string(token.c_str()));
  struct Sent {
    Answer answer;
    guint id;
  };
  auto* s = new Sent{answer, w->id};
  g_dbus_connection_call(
      bus, kBus, kPath, interface, method, args(&options), nullptr, G_DBUS_CALL_FLAGS_NONE, -1, nullptr,
      [](GObject* o, GAsyncResult* r, gpointer d) {
        auto* sent = static_cast<Sent*>(d);
        g_autoptr(GError) error = nullptr;
        g_autoptr(GVariant) v = g_dbus_connection_call_finish(G_DBUS_CONNECTION(o), r, &error);
        if (error != nullptr) {
          g_warning("portal: %s", error->message);
          g_dbus_connection_signal_unsubscribe(bus, sent->id);
          sent->answer(2, nullptr);
        }
        delete sent;
      },
      s);
}

void reply(FlMethodCall* call, bool ok) {
  g_autoptr(FlValue) v = fl_value_new_bool(ok);
  fl_method_call_respond_success(call, v, nullptr);
  g_object_unref(call);
}

void read_streams(GVariant* results) {
  g_autoptr(GVariant) streams = g_variant_lookup_value(results, "streams", G_VARIANT_TYPE("a(ua{sv})"));
  if (streams == nullptr || g_variant_n_children(streams) == 0) return;
  g_autoptr(GVariant) props = nullptr;
  g_variant_get_child(streams, 0, "(u@a{sv})", &stream, &props);
  gint w = 0, h = 0;
  if (g_variant_lookup(props, "size", "(ii)", &w, &h) && w > 0 && h > 0) {
    width = w;
    height = h;
  }
}

void start(FlMethodCall* call) {
  if (ready) return reply(call, true);
  if (asking) return reply(call, false);
  if (bus == nullptr) bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return reply(call, false);
  asking = true;
  auto fail = [call]() {
    asking = false;
    reply(call, false);
  };
  request(
      kRemote, "CreateSession",
      [](GVariantBuilder* o) {
        g_variant_builder_add(o, "{sv}", "session_handle_token", g_variant_new_string("ingun"));
        return g_variant_new("(a{sv})", o);
      },
      [call, fail](uint32_t code, GVariant* r) {
        const gchar* handle = nullptr;
        if (code != 0 || r == nullptr || !g_variant_lookup(r, "session_handle", "&s", &handle)) return fail();
        session = handle;
        g_dbus_connection_signal_subscribe(
            bus, kBus, "org.freedesktop.portal.Session", "Closed", session.c_str(), nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
            [](GDBusConnection*, const gchar*, const gchar*, const gchar*, const gchar*, GVariant*, gpointer) { ready = false; }, nullptr, nullptr);
        request(
            kRemote, "SelectDevices",
            [](GVariantBuilder* o) {
              // Keyboard and mouse.
              g_variant_builder_add(o, "{sv}", "types", g_variant_new_uint32(3));
              // Until the person takes it back.
              g_variant_builder_add(o, "{sv}", "persist_mode", g_variant_new_uint32(2));
              g_autofree gchar* old = nullptr;
              if (g_file_get_contents(token_file().c_str(), &old, nullptr, nullptr) && *old) {
                g_variant_builder_add(o, "{sv}", "restore_token", g_variant_new_string(old));
              }
              return g_variant_new("(oa{sv})", session.c_str(), o);
            },
            [call, fail](uint32_t code, GVariant*) {
              if (code != 0) return fail();
              // Positions on the screen are given within a shared screen.
              request(
                  "org.freedesktop.portal.ScreenCast", "SelectSources",
                  [](GVariantBuilder* o) {
                    g_variant_builder_add(o, "{sv}", "types", g_variant_new_uint32(1));
                    return g_variant_new("(oa{sv})", session.c_str(), o);
                  },
                  [call, fail](uint32_t code, GVariant*) {
                    if (code != 0) return fail();
                    request(
                        kRemote, "Start", [](GVariantBuilder* o) { return g_variant_new("(osa{sv})", session.c_str(), "", o); },
                        [call, fail](uint32_t code, GVariant* r) {
                          if (code != 0 || r == nullptr) return fail();
                          read_streams(r);
                          const gchar* token = nullptr;
                          if (g_variant_lookup(r, "restore_token", "&s", &token)) {
                            g_file_set_contents_full(token_file().c_str(), token, -1, G_FILE_SET_CONTENTS_CONSISTENT, 0600, nullptr);
                          }
                          asking = false;
                          ready = true;
                          reply(call, true);
                        });
                  });
            });
      });
}

void notify(const char* method, GVariant* args) {
  if (!ready) {
    g_variant_unref(g_variant_ref_sink(args));
    return;
  }
  g_dbus_connection_call(bus, kBus, kPath, kRemote, method, args, nullptr, G_DBUS_CALL_FLAGS_NO_AUTO_START, -1, nullptr, nullptr, nullptr);
}

GVariant* none() {
  return g_variant_new_array(G_VARIANT_TYPE("{sv}"), nullptr, 0);
}

double number(FlValue* args, const char* key) {
  FlValue* v = fl_value_lookup_string(args, key);
  if (v == nullptr) return 0;
  return fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT ? fl_value_get_float(v) : static_cast<double>(fl_value_get_int(v));
}

void on_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const std::string name = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  const char* s = session.c_str();
  auto down = [args]() -> uint32_t { return fl_value_get_bool(fl_value_lookup_string(args, "d")) ? 1 : 0; };
  if (name == "portalStart") return start(FL_METHOD_CALL(g_object_ref(call)));
  if (name == "portalReady") return reply(FL_METHOD_CALL(g_object_ref(call)), ready);
  if (name == "portalMove") {
    notify("NotifyPointerMotionAbsolute", g_variant_new("(o@a{sv}udd)", ready ? s : "/", none(), stream, number(args, "x") * (width - 1), number(args, "y") * (height - 1)));
  } else if (name == "portalButton") {
    notify("NotifyPointerButton", g_variant_new("(o@a{sv}iu)", ready ? s : "/", none(), static_cast<gint32>(number(args, "b")), down()));
  } else if (name == "portalWheel") {
    notify("NotifyPointerAxis", g_variant_new("(o@a{sv}dd)", ready ? s : "/", none(), number(args, "x"), number(args, "y")));
  } else if (name == "portalKey") {
    notify("NotifyKeyboardKeycode", g_variant_new("(o@a{sv}iu)", ready ? s : "/", none(), static_cast<gint32>(number(args, "c")), down()));
  } else if (name == "portalSym") {
    notify("NotifyKeyboardKeysym", g_variant_new("(o@a{sv}iu)", ready ? s : "/", none(), static_cast<gint32>(number(args, "s")), down()));
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

}  // namespace

void portal_register(FlBinaryMessenger* messenger) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(messenger, "ingun/native", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, on_call, nullptr, nullptr);
}
