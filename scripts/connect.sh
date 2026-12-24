#!/bin/bash
# Same as clicking the menu bar icon; bind it to a hotkey in any launcher.
osascript -l JavaScript -e 'ObjC.import("Foundation"); $.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately("com.pknspace.nimay.connect", $(), $(), true)' >/dev/null
