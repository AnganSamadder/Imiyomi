# Review keyboard without an accessory row

CUA captures from the network-denied vocabulary fixture on iOS 26.0.1.

- Done and its toolbar row are absent.
- Submit stays above the keyboard. Its fill continues behind the rounded corners.
- The existing draft remains unchanged.
- Native tests cover accessory absence, editing-end notification, draft preservation,
  atomic typing, and the unchanged Return submission boundary.

The scroll-dismissal policy remains `.immediately`. The Simulator gesture bridge
did not confirm an end-to-end swipe; callback tests are not a substitute for that.

Colors are calibrated against these captures and the supplied iOS 27 phone image.
UIKit exposes no public keyboard-background color, so future system materials,
third-party keyboards, or accessibility appearance settings may differ.

![Dark keyboard](dark.png)
![Light keyboard](light.png)
