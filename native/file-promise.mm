#include <node_api.h>
#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSMutableSet *activePromises;
static dispatch_queue_t downloadQueue;

static NSString *StringProperty(napi_env env, napi_value object, const char *name) {
  napi_value value;
  if (napi_get_named_property(env, object, name, &value) != napi_ok) return @"";
  size_t length = 0;
  if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok) return @"";
  NSMutableData *data = [NSMutableData dataWithLength:length + 1];
  napi_get_value_string_utf8(env, value, static_cast<char *>(data.mutableBytes), length + 1, &length);
  return [NSString stringWithUTF8String:static_cast<const char *>(data.bytes)] ?: @"";
}

@interface DPTPromiseContext : NSObject <NSFilePromiseProviderDelegate, NSDraggingSource>
@property(nonatomic, copy) NSString *fileName;
@property(nonatomic, copy) NSString *executable;
@property(nonatomic, copy) NSString *address;
@property(nonatomic, copy) NSString *serial;
@property(nonatomic, copy) NSString *clientId;
@property(nonatomic, copy) NSString *key;
@property(nonatomic, copy) NSString *remotePath;
@end

@implementation DPTPromiseContext
- (NSString *)filePromiseProvider:(NSFilePromiseProvider *)provider fileNameForType:(NSString *)fileType {
  return self.fileName;
}

- (void)filePromiseProvider:(NSFilePromiseProvider *)provider writePromiseToURL:(NSURL *)url completionHandler:(void (^)(NSError *error))completionHandler {
  dispatch_async(downloadQueue, ^{
    NSURL *destination = url.hasDirectoryPath ? [url URLByAppendingPathComponent:self.fileName] : url;
    NSMutableArray<NSString *> *arguments = [NSMutableArray array];
    if (self.address.length) [arguments addObjectsFromArray:@[@"--addr", self.address]];
    else if (self.serial.length) [arguments addObjectsFromArray:@[@"--serial", self.serial]];
    [arguments addObjectsFromArray:@[@"--client-id", self.clientId, @"--key", self.key, @"download", self.remotePath, destination.path]];

    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:self.executable];
    task.arguments = arguments;
    task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    NSError *launchError = nil;
    BOOL launched = [task launchAndReturnError:&launchError];
    if (launched) [task waitUntilExit];
    NSError *result = launchError;
    if (launched && task.terminationStatus != 0) {
      result = [NSError errorWithDomain:@"DigitalPaperManager.FilePromise" code:task.terminationStatus userInfo:@{NSLocalizedDescriptionKey: @"Digital Paper download failed."}];
    }
    if (result) [[NSFileManager defaultManager] removeItemAtURL:destination error:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
      completionHandler(result);
      [activePromises removeObject:self];
    });
  });
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
  return NSDragOperationCopy;
}

- (BOOL)ignoreModifierKeysForDraggingSession:(NSDraggingSession *)session { return YES; }

- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)screenPoint operation:(NSDragOperation)operation {
  if (operation == NSDragOperationNone) [activePromises removeObject:self];
}
@end

static napi_value IsSupported(napi_env env, napi_callback_info info) {
  napi_value result;
  napi_get_boolean(env, true, &result);
  return result;
}

static napi_value StartFilePromise(napi_env env, napi_callback_info info) {
  size_t argc = 2;
  napi_value argv[2];
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  if (argc != 2) { napi_throw_type_error(env, nullptr, "Expected native view handle and options"); return nullptr; }

  void *buffer = nullptr;
  size_t length = 0;
  if (napi_get_buffer_info(env, argv[0], &buffer, &length) != napi_ok || length < sizeof(void *)) {
    napi_throw_type_error(env, nullptr, "Invalid native view handle"); return nullptr;
  }
  __unsafe_unretained NSView *view = nil;
  memcpy(&view, buffer, sizeof(view));
  if (!view) { napi_throw_error(env, nullptr, "Native view is unavailable"); return nullptr; }

  DPTPromiseContext *context = [[DPTPromiseContext alloc] init];
  context.fileName = StringProperty(env, argv[1], "fileName");
  context.executable = StringProperty(env, argv[1], "executable");
  context.address = StringProperty(env, argv[1], "address");
  context.serial = StringProperty(env, argv[1], "serial");
  context.clientId = StringProperty(env, argv[1], "clientId");
  context.key = StringProperty(env, argv[1], "key");
  context.remotePath = StringProperty(env, argv[1], "remotePath");

  if (!context.fileName.length || !context.executable.length || !context.remotePath.length) {
    napi_throw_error(env, nullptr, "Incomplete file promise options"); return nullptr;
  }

  NSFilePromiseProvider *provider = [[NSFilePromiseProvider alloc] initWithFileType:@"com.adobe.pdf" delegate:context];
  NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:provider];
  NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
  NSImage *icon;
  if (@available(macOS 12.0, *)) {
    icon = [workspace iconForContentType:UTTypePDF];
  } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    icon = [workspace iconForFileType:@"pdf"];
#pragma clang diagnostic pop
  }
  NSWindow *window = view.window;
  NSEvent *event = NSApp.currentEvent;
  if (!event || (event.type != NSEventTypeLeftMouseDown && event.type != NSEventTypeLeftMouseDragged)) {
    NSPoint point = window.mouseLocationOutsideOfEventStream;
    event = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged location:point modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1.0];
  }
  NSPoint point = [view convertPoint:event.locationInWindow fromView:nil];
  [item setDraggingFrame:NSMakeRect(point.x - 32, point.y - 32, 64, 64) contents:icon];
  [activePromises addObject:context];
  [view beginDraggingSessionWithItems:@[item] event:event source:context];

  napi_value result;
  napi_get_boolean(env, true, &result);
  return result;
}

static napi_value Initialize(napi_env env, napi_value exports) {
  activePromises = [NSMutableSet set];
  downloadQueue = dispatch_queue_create("org.digital-paper-manager.file-promises", DISPATCH_QUEUE_SERIAL);
  napi_property_descriptor properties[] = {
    {"isSupported", nullptr, IsSupported, nullptr, nullptr, nullptr, napi_default, nullptr},
    {"startFilePromise", nullptr, StartFilePromise, nullptr, nullptr, nullptr, napi_default, nullptr}
  };
  napi_define_properties(env, exports, 2, properties);
  return exports;
}

NAPI_MODULE(NODE_GYP_MODULE_NAME, Initialize)
