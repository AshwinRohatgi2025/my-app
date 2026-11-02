#include "pushtotalk.h"
#include <Carbon/Carbon.h>
namespace {
struct NativeShortcut { EventHotKeyRef key = nullptr; EventHandlerRef handler = nullptr; };
OSStatus handleShortcut(EventHandlerCallRef, EventRef event, void *context) {
 EventHotKeyID id{};
 if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, nullptr, sizeof(id), nullptr, &id) != noErr
     || id.signature != 0x4c5a5054 || id.id != 1) return eventNotHandledErr;
 auto *control = static_cast<PushToTalk *>(context);
 control->setHeld(GetEventKind(event) == kEventHotKeyPressed);
 return noErr;
}
}
bool PushToTalk::registerMacShortcut() {
 auto *state = new NativeShortcut;
 const EventTypeSpec events[] = {{kEventClassKeyboard, kEventHotKeyPressed}, {kEventClassKeyboard, kEventHotKeyReleased}};
 if (InstallEventHandler(GetApplicationEventTarget(), handleShortcut, 2, events, this, &state->handler) != noErr) {
  delete state; return false;
 }
 const EventHotKeyID id{0x4c5a5054, 1};
 if (RegisterEventHotKey(kVK_Space, controlKey | optionKey, id, GetApplicationEventTarget(), 0, &state->key) != noErr) {
  RemoveEventHandler(state->handler); delete state; return false;
 }
 m_mac = state; return true;
}
void PushToTalk::unregisterMacShortcut() {
 auto *state = static_cast<NativeShortcut *>(m_mac);
 if (!state) return;
 if (state->key) UnregisterEventHotKey(state->key);
 if (state->handler) RemoveEventHandler(state->handler);
 delete state; m_mac = nullptr;
}
