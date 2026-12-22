#include "core/config/engine.h"
#include "core/object/class_db.h"
#include "core/object/object.h"

#import <Foundation/Foundation.h>
#import <AVFAudio/AVFAudio.h>
#include <deque>
#include <mutex>
#include <string>

extern "C" void bf_mobile_store_start(const char *, int64_t, void (*)(const char *));
extern "C" void bf_mobile_store_request(const char *);
extern "C" void bf_mobile_store_stop();
extern "C" int32_t bf_mobile_gc_status();
extern "C" void bf_mobile_share(const char *);
extern "C" void bf_mobile_game_center(const char *);
extern "C" void bf_mobile_analytics_init();
extern "C" void bf_mobile_analytics_deinit();

namespace {
std::deque<std::string> inbox;
std::mutex inbox_lock;
// StoreKit callbacks may outlive a Godot scene. Only poll() calls into Godot.
void enqueue(const char *payload) {
    std::lock_guard<std::mutex> guard(inbox_lock);
    inbox.emplace_back(payload);
}
}

class MobileServices : public Object {
    GDCLASS(MobileServices, Object)

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("start", "product_id", "cutoff"), &MobileServices::start);
        ClassDB::bind_method(D_METHOD("request", "action"), &MobileServices::request);
        ClassDB::bind_method(D_METHOD("gc_status"), &MobileServices::gc_status);
        ClassDB::bind_method(D_METHOD("share_text", "text"), &MobileServices::share_text);
        ClassDB::bind_method(D_METHOD("game_center", "report"), &MobileServices::game_center);
        ClassDB::bind_method(D_METHOD("cloud_list"), &MobileServices::cloud_list);
        ClassDB::bind_method(D_METHOD("cloud_save", "data"), &MobileServices::cloud_save);
        ClassDB::bind_method(D_METHOD("silent_playback", "enabled"), &MobileServices::silent_playback);
        ClassDB::bind_method(D_METHOD("poll"), &MobileServices::poll);
    }

public:
    bool silent_playback(bool enabled) {
        // Keep Godot in charge of activation and interruption recovery.
        NSError *error = nil;
        BOOL ok = [[AVAudioSession sharedInstance]
            setCategory:(enabled ? AVAudioSessionCategoryPlayback : AVAudioSessionCategoryAmbient)
            withOptions:(enabled ? AVAudioSessionCategoryOptionMixWithOthers : 0)
            error:&error];
        if (!ok) NSLog(@"MobileServices audio session: %@", error);
        return ok;
    }

    // Separate slots keep offline saves on two devices from overwriting one another.
    String cloud_list() {
        if (![NSFileManager defaultManager].ubiquityIdentityToken) return String();
        auto store = [NSUbiquitousKeyValueStore defaultStore];
        [store synchronize];
        NSMutableArray *slots = [NSMutableArray array];
        NSDictionary *items = store.dictionaryRepresentation;
        for (NSString *key in items) {
            if ([key hasPrefix:@"bfmobile.v1."] && [items[key] isKindOfClass:NSString.class])
                [slots addObject:items[key]];
        }
        NSData *bytes = [NSJSONSerialization dataWithJSONObject:slots options:0 error:nil];
        return String::utf8((const char *)bytes.bytes, bytes.length);
    }
    bool cloud_save(String data) {
        if (![NSFileManager defaultManager].ubiquityIdentityToken) return false;
        auto store = [NSUbiquitousKeyValueStore defaultStore];
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        NSString *slot = [prefs stringForKey:@"bfMobileCloudSlot"];
        if (!slot) {
            slot = [@"bfmobile.v1." stringByAppendingString:NSUUID.UUID.UUIDString];
            [prefs setObject:slot forKey:@"bfMobileCloudSlot"];
        }
        NSString *value = [NSString stringWithUTF8String:data.utf8().get_data()];
        NSUInteger size = [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *items = store.dictionaryRepresentation;
        for (NSString *key in items) {
            if (![key isEqualToString:slot] && [items[key] isKindOfClass:NSString.class])
                size += [items[key] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        }
        if (size > 900000) return false;
        [store setString:value forKey:slot];
        return [store synchronize];
    }
    bool gc_status() { return bf_mobile_gc_status() == 1; }
    void share_text(String text) { bf_mobile_share(text.utf8().get_data()); }
    void game_center(String report) { bf_mobile_game_center(report.utf8().get_data()); }
    void start(String id, int64_t cutoff) {
        bf_mobile_store_start(id.utf8().get_data(), cutoff, enqueue);
    }
    void request(String action) {
        bf_mobile_store_request(action.utf8().get_data());
    }
    String poll() {
        std::lock_guard<std::mutex> guard(inbox_lock);
        if (inbox.empty()) return String();
        String result = String::utf8(inbox.front().c_str());
        inbox.pop_front();
        return result;
    }
};

static MobileServices *store = nullptr;

// Godot's iOS exporter emits C++ extern declarations for both .gdip symbols.
void bf_mobile_store_init() {
    ClassDB::register_class<MobileServices>();
    store = memnew(MobileServices);
    Engine::get_singleton()->add_singleton(Engine::Singleton("MobileServices", store));
    bf_mobile_analytics_init();
}

void bf_mobile_store_deinit() {
    bf_mobile_analytics_deinit();
    bf_mobile_store_stop();
    Engine::get_singleton()->remove_singleton("MobileServices");
    memdelete(store);
    store = nullptr;
}
