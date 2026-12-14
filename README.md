<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/icon/icon-dark.png">
  <img src="assets/icon/icon.png" width="80" height="80" alt="">
</picture>

# Imprint · A 3D Touch experiment

How close can we get to 3D Touch on an iPhone without any extra hardware?

I’m playing around with whether tiny changes in how your finger touches the screen are enough to tell a light touch, a Peek and a Pop apart. It’s still early, so for now it’s just something to mess around with.

[**Imprint Lab**](ImprintLab.md) plots a press score and gives you a haptic click when it crosses a threshold. [**Imprint Map**](ImprintMap.md) draws each finger’s estimated contact shape so you can see what changed. Both apps save recordings locally and can export them as CSV.

## Try it

Open `TouchLab.xcodeproj` in Xcode. Choose the **TouchLab** scheme for Lab or **ImprintMap** for Map. Select your signing team, set a unique bundle identifier for the target and run it on an iPhone with iOS 17.5 or later.

1. In Lab, open **Press settings** and turn on **Enable Peek**.
2. Rest your finger lightly on the pad. Slowly press until you feel the first click (Peek). See if you can hold it there.
3. Press a little harder for a second click (Pop), then ease off without lifting. Can you get back to Peek?

Try changing the sensitivity or switching to Map to see how your fingertip spreads as you press.

## What the score means

The score estimates a press from changes in finger contact. It can exceed 100% and doesn’t measure force. The [detector notes](ImprintLab.md#how-smart-detects-a-press) explain how Lab handles flat landings, movement and repeated presses.

Both apps use private iOS APIs to read extra digitizer data from touches delivered to the app. Those readings can vary or disappear across iOS versions. When they’re unavailable at touchdown, Lab can fall back to UIKit’s touch radius and Map can draw a circle.
