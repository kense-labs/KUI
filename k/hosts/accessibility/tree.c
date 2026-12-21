#include <stdint.h>
#include <stdbool.h>
typedef struct {const uint8_t *data; int64_t len;} Bytes;

#ifdef __APPLE__
@import AppKit;

static NSString *string(Bytes value) {
    return [[NSString alloc] initWithBytes:value.data length:value.len encoding:NSUTF8StringEncoding];
}
@class KGAXTree;
@interface KGAXButton : NSAccessibilityElement
@property(nonatomic,weak) KGAXTree *owner;
@property(nonatomic) int64_t key;
@property(nonatomic) NSRect localFrame;
@end

@interface KGAXField : KGAXButton
@property(nonatomic,copy) NSString *content;
@property(nonatomic) NSRange selection;
@property(nonatomic) BOOL pending;
@property(nonatomic) BOOL inputFocus;
@property(nonatomic) int64_t revision;
@end

@interface KGAXTree : NSObject
@property(nonatomic,strong) NSView *view;
@property(nonatomic,copy) NSArray *previous;
@property(nonatomic,strong) NSMutableDictionary<NSNumber *, KGAXButton *> *current;
@property(nonatomic,strong) NSMutableArray<KGAXButton *> *next;
@property(nonatomic,strong) NSMutableArray<KGAXButton *> *pressed;
@end

@implementation KGAXTree
@end
@implementation KGAXButton
- (BOOL)accessibilityPerformPress {
    KGAXTree *tree=self.owner;
    if (!tree || tree.current[@(self.key)]!=self || !self.accessibilityEnabled) return NO;
    [tree.pressed addObject:self];
    return YES;
}
- (NSRect)accessibilityFrame {
    NSView *view=self.owner.view;
    if (!view.window) return self.localFrame;
    NSRect box=self.localFrame;
    if (!view.flipped) box.origin.y=view.bounds.size.height-NSMaxY(box);
    return [view.window convertRectToScreen:[view convertRect:box toView:nil]];
}
@end
@implementation KGAXField
- (id)accessibilityValue {return self.content;}
- (void)setAccessibilityValue:(id)value {
    if (![value isKindOfClass:NSString.class] ||
        [value rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location!=NSNotFound) return;
    self.content=value;
    self.selection=NSMakeRange(self.content.length,0);
    self.pending=YES;
}
- (BOOL)isAccessibilityFocused {return self.inputFocus;}
- (void)setAccessibilityFocused:(BOOL)focused {
    if (focused && !self.inputFocus) self.pending=YES;
    self.inputFocus=focused;
}
- (NSInteger)accessibilityNumberOfCharacters {return self.content.length;}
- (NSRange)accessibilitySelectedTextRange {return self.selection;}
- (NSString *)accessibilitySelectedText {return [self.content substringWithRange:self.selection];}
- (void)setAccessibilitySelectedTextRange:(NSRange)range {
    if (range.location>self.content.length || range.length>self.content.length-range.location) return;
    self.selection=range;
    self.pending=YES;
}
- (BOOL)accessibilityPerformPress {self.pending=YES;return YES;}
- (BOOL)isAccessibilitySelectorAllowed:(SEL)selector {
    if (selector==@selector(setAccessibilitySelectedTextRange:) ||
        selector==@selector(setAccessibilityValue:) ||
        selector==@selector(setAccessibilityFocused:)) return YES;
    return [super isAccessibilitySelectorAllowed:selector];
}
@end
static KGAXTree *tree(uint64_t handle) {
    return (__bridge KGAXTree *)(void *)(uintptr_t)handle;
}
uint64_t kg_ax_create(Bytes title, bool detached) {
    @autoreleasepool {
        NSView *root=nil;
        if (detached) root=[[NSView alloc] initWithFrame:NSMakeRect(0,0,1100,640)];
        else {
            NSString *wanted=string(title);
            for (NSWindow *window in NSApp.windows) {
                if (![window.title isEqualToString:wanted]) continue;
                if (root) return 0;
                root=window.contentView;
            }
        }
        if (!root) return 0;
        KGAXTree *t=[KGAXTree new];
        t.view=root;
        t.previous=root.accessibilityChildren;
        t.current=[NSMutableDictionary dictionary];
        t.next=[NSMutableArray array];
        t.pressed=[NSMutableArray array];
        return (uintptr_t)(__bridge_retained void *)t;
    }
}
void kg_ax_free(uint64_t handle) {
    @autoreleasepool {
        KGAXTree *t=(__bridge_transfer KGAXTree *)(void *)(uintptr_t)handle;
        t.view.accessibilityChildren=t.previous;
    }
}
void kg_ax_add(uint64_t handle,int64_t key,Bytes label,bool enabled,int64_t checked,
               float x,float y,float w,float h) {
    @autoreleasepool {
        KGAXTree *t=tree(handle);
        NSString *name=string(label);
        NSString *role=checked<0 ? NSAccessibilityButtonRole : NSAccessibilityCheckBoxRole;
        KGAXButton *node=t.current[@(key)];
        if (!node || ![node.accessibilityLabel isEqualToString:name] ||
                ![node.accessibilityRole isEqualToString:role]) {
            node=[KGAXButton new];
            node.key=key;
            node.owner=t;
            node.accessibilityParent=t.view;
            node.accessibilityRole=role;
            node.accessibilityLabel=name;
            node.accessibilityElement=YES;
        }
        node.localFrame=NSMakeRect(x,y,w,h);
        node.accessibilityEnabled=enabled;
        NSNumber *value=checked<0 ? nil : @(checked);
        if (value && ![value isEqual:node.accessibilityValue]) {
            node.accessibilityValue=value;
            if (t.view.window) NSAccessibilityPostNotification(node,NSAccessibilityValueChangedNotification);
        }
        [t.next addObject:node];
    }
}
void kg_ax_field(uint64_t handle,int64_t key,Bytes label,Bytes value,int64_t revision,
                 int64_t start,int64_t end,bool focused,float x,float y,float w,float h) {
    @autoreleasepool {
        KGAXTree *t=tree(handle);
        KGAXField *field=(KGAXField *)t.current[@(key)];
        NSString *name=string(label);
        if (![field isKindOfClass:KGAXField.class] || ![field.accessibilityLabel isEqual:name]) {
            field=[KGAXField new];
            field.owner=t;
            field.key=key;
            field.accessibilityRole=NSAccessibilityTextFieldRole;
            field.accessibilityLabel=name;
            field.accessibilityParent=t.view;
            field.accessibilityEnabled=YES;
            field.accessibilityElement=YES;
        }
        NSString *text=string(value);
        if (!text || start<0 || start>end || end>text.length) return;
        field.localFrame=NSMakeRect(x,y,w,h);
        BOOL changed=![field.content isEqualToString:text];
        BOOL selectionChanged=!NSEqualRanges(field.selection,NSMakeRange(start,end-start));
        field.content=text;
        field.selection=NSMakeRange(start,end-start);
        field.revision=revision;
        field.pending=NO;
        field.inputFocus=focused;
        [t.next addObject:field];
        if (changed && t.view.window) NSAccessibilityPostNotification(field,NSAccessibilityValueChangedNotification);
        if (selectionChanged && t.view.window) NSAccessibilityPostNotification(field,NSAccessibilitySelectedTextChangedNotification);
    }
}
int64_t kg_ax_edits(uint64_t handle,int64_t key,int64_t revision) {
    @autoreleasepool {
        KGAXField *field=(KGAXField *)tree(handle).current[@(key)];
        if (![field isKindOfClass:KGAXField.class] || !field.pending) return -1;
        if(field.revision!=revision) {field.pending=NO;return -1;}
        return [field.content lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    }
}
bool kg_ax_take(uint64_t handle,int64_t key,int64_t revision,Bytes destination,int64_t *start,int64_t *end) {
    @autoreleasepool {
        if (destination.len!=kg_ax_edits(handle,key,revision)) return false;
        KGAXField *field=(KGAXField *)tree(handle).current[@(key)];
        if (destination.len) memcpy((void *)destination.data,field.content.UTF8String,destination.len);
        *start=field.selection.location;
        *end=NSMaxRange(field.selection);
        field.pending=NO;
        return true;
    }
}
bool kg_ax_set(uint64_t handle,int64_t key,Bytes value,int64_t start,int64_t end) {
    @autoreleasepool {
        KGAXField *field=(KGAXField *)tree(handle).current[@(key)];
        if (![field isKindOfClass:KGAXField.class]) return false;
        [field setAccessibilityValue:string(value)];
        [field setAccessibilitySelectedTextRange:NSMakeRange(start,end-start)];
        return [field.accessibilityValue isEqualToString:string(value)];
    }
}
void kg_ax_publish(uint64_t handle) {
    @autoreleasepool {
        KGAXTree *t=tree(handle);
        BOOL changed=![t.next isEqualToArray:t.view.accessibilityChildren];
        [t.current removeAllObjects];
        for (KGAXButton *node in t.next) t.current[@(node.key)]=node;
        if (changed) {
            t.view.accessibilityChildren=[t.next copy];
            if (t.view.window) NSAccessibilityPostNotification(t.view,NSAccessibilityLayoutChangedNotification);
        }
        [t.next removeAllObjects];
    }
}
int64_t kg_ax_poll(uint64_t handle) {
    @autoreleasepool {
        KGAXTree *t=tree(handle);
        while(t.pressed.count) {
            KGAXButton *node=t.pressed.firstObject;
            [t.pressed removeObjectAtIndex:0];
            if (node==t.current[@(node.key)] && node.accessibilityEnabled) return node.key;
        }
        return 0;
    }
}
bool kg_ax_press(uint64_t handle,int64_t key,Bytes label,int64_t checked) {
    @autoreleasepool {
        KGAXTree *t=tree(handle);
        for (KGAXButton *node in t.view.accessibilityChildren) {
            if (node.key!=key || ![node.accessibilityLabel isEqualToString:string(label)] ||
                NSIsEmptyRect(node.accessibilityFrame)) continue;
            if (checked>=0 && ![node.accessibilityValue isEqual:@(checked)]) continue;
            return [node accessibilityPerformPress];
        }
        return false;
    }
}
#else
void kg_ax_field(uint64_t h,int64_t k,Bytes n,Bytes v,int64_t rev,int64_t a,int64_t b,bool f,float x,float y,float w,float height) {}
int64_t kg_ax_edits(uint64_t h,int64_t k,int64_t r) {return -1;}
bool kg_ax_take(uint64_t h,int64_t k,int64_t r,Bytes dest,int64_t *a,int64_t *b) {return false;}
bool kg_ax_set(uint64_t h,int64_t k,Bytes v,int64_t a,int64_t b) {return false;}
uint64_t kg_ax_create(Bytes t,bool d) {return 0;}
void kg_ax_free(uint64_t h) {}
void kg_ax_add(uint64_t h,int64_t k,Bytes l,bool e,int64_t c,float x,float y,float w,float height) {}
void kg_ax_publish(uint64_t h) {}
int64_t kg_ax_poll(uint64_t h) {return 0;}
bool kg_ax_press(uint64_t h,int64_t k,Bytes l,int64_t c) {return false;}
#endif
