#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <mach/mach.h>
#import <StoreKit/StoreKit.h>

@protocol BFMobileCrashReports
+ (id<BFMobileCrashReports>)crashlytics;
- (void)sendUnsentReports;
- (void)deleteUnsentReports;
@end

static id<BFMobileCrashReports> reports() {
    Class<BFMobileCrashReports> cls = (Class<BFMobileCrashReports>)NSClassFromString(@"FIRCrashlytics");
    return [cls crashlytics];
}
#include "core/config/engine.h"
#include "core/object/class_db.h"
#include "core/object/object.h"

// The Godot archive is built before SwiftPM resolves the optional SDK.
// -ObjC in the final target keeps the Firebase classes available at runtime.
@protocol BFMobileFirebaseApp
+ (void)configure;
+ (id)defaultApp;
@end

@protocol BFMobileFirebaseAnalytics
+ (void)setAnalyticsCollectionEnabled:(BOOL)enabled;
+ (void)resetAnalyticsData;
+ (void)logEventWithName:(NSString *)name parameters:(NSDictionary *)parameters;
@end

class BFMobileAnalytics : public Object {
    GDCLASS(BFMobileAnalytics, Object)
    bool enabled = false;

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("memory_mb"), &BFMobileAnalytics::memory_mb);
        ClassDB::bind_method(D_METHOD("thermal_state"), &BFMobileAnalytics::thermal_state);
        ClassDB::bind_method(D_METHOD("review"), &BFMobileAnalytics::review);
        ClassDB::bind_method(D_METHOD("available"), &BFMobileAnalytics::available);
        ClassDB::bind_method(D_METHOD("set_collection", "allow"), &BFMobileAnalytics::set_collection);
        ClassDB::bind_method(D_METHOD("log_event", "event_name", "json"), &BFMobileAnalytics::log_event);
    }

public:
    bool review() {
        if (![NSThread isMainThread]) return false;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive ||
                ![scene isKindOfClass:UIWindowScene.class]) continue;
            NSString *key = @"BFMobileReviewRequestedVersion";
            NSString *version = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            if (!version.length || [[defaults stringForKey:key] isEqualToString:version]) return false;
            [defaults setObject:version forKey:key];
            [SKStoreReviewController requestReviewInScene:(UIWindowScene *)scene];
            return true;
        }
        return false;
    }

    int thermal_state() { return (int)NSProcessInfo.processInfo.thermalState; }

    int memory_mb() {
        task_vm_info_data_t info = {};
        mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
        if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) return -1;
        return (int)(info.phys_footprint / 1048576);
    }

    bool available() {
        NSBundle *bundle = NSBundle.mainBundle;
        NSString *file = [bundle pathForResource:@"GoogleService-Info" ofType:@"plist"];
        if (!file) return false;
        NSDictionary *config = [NSDictionary dictionaryWithContentsOfFile:file];
        Class app = NSClassFromString(@"FIRApp");
        Class analytics = NSClassFromString(@"FIRAnalytics");
        return [config[@"BUNDLE_ID"] isEqualToString:bundle.bundleIdentifier] &&
               [config[@"GOOGLE_APP_ID"] length] > 0 &&
               [app respondsToSelector:@selector(configure)] &&
               [app respondsToSelector:@selector(defaultApp)] &&
               [analytics respondsToSelector:@selector(setAnalyticsCollectionEnabled:)] &&
               [analytics respondsToSelector:@selector(resetAnalyticsData)] &&
               [analytics respondsToSelector:@selector(logEventWithName:parameters:)];
    }

    bool set_collection(bool allow) {
        if (!available()) return false;
        Class<BFMobileFirebaseApp> app = (Class<BFMobileFirebaseApp>)NSClassFromString(@"FIRApp");
        Class<BFMobileFirebaseAnalytics> analytics = (Class<BFMobileFirebaseAnalytics>)NSClassFromString(@"FIRAnalytics");
        if (!allow) {
            if (enabled) {
                [analytics setAnalyticsCollectionEnabled:NO];
                [analytics resetAnalyticsData];
                [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"BFMobileDiscardPending"];
                [reports() deleteUnsentReports];
            }
            enabled = false;
            return false;
        }
        bool fresh = ![app defaultApp];
        if (fresh) [app configure];
        if (![app defaultApp]) return false;
        // Automatic reporting stays off. Never upload queued reports after revocation.
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        if ([defaults boolForKey:@"BFMobileDiscardPending"]) {
            [reports() deleteUnsentReports];
            if (fresh) [defaults removeObjectForKey:@"BFMobileDiscardPending"];
        } else {
            [reports() sendUnsentReports];
        }
        [analytics setAnalyticsCollectionEnabled:YES];
        enabled = true;
        return true;
    }

    void log_event(String event_name, String json) {
        if (!enabled) return;
        @autoreleasepool {
            NSString *key = [NSString stringWithUTF8String:event_name.utf8().get_data()];
            CharString bytes = json.utf8();
            NSData *payload = [NSData dataWithBytes:bytes.get_data() length:bytes.length()];
            id fields = [NSJSONSerialization JSONObjectWithData:payload options:0 error:nullptr];
            if (![fields isKindOfClass:NSDictionary.class]) return;
            Class<BFMobileFirebaseAnalytics> analytics = (Class<BFMobileFirebaseAnalytics>)NSClassFromString(@"FIRAnalytics");
            [analytics logEventWithName:key parameters:fields];
        }
    }
};

static BFMobileAnalytics *instance = nullptr;
extern "C" void bf_mobile_analytics_init() {
    ClassDB::register_class<BFMobileAnalytics>();
    instance = memnew(BFMobileAnalytics);
    Engine::get_singleton()->add_singleton(Engine::Singleton("BFMobileAnalytics", instance));
}
extern "C" void bf_mobile_analytics_deinit() {
    Engine::get_singleton()->remove_singleton("BFMobileAnalytics");
    memdelete(instance);
    instance = nullptr;
}
