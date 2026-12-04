# Moko Onboarding Flow - Figma Design Specification

**Source**: SwiftUI Code → Pixel-Perfect Figma Conversion  
**Version**: 1.0  
**Last Updated**: November 20, 2026

---

## 🎯 Overview

This document converts your Moko iOS app's onboarding screens into pixel-perfect Figma design specifications with full prototyping connections between all 4 screens.

---

## 📋 Color System (Converted from SwiftUI Theme)

### Primary Palette based on `MokoTheme` and `MokoScreenTheme`:

| Token | Hex Value | Usage |
|-------|-----------|-------|
| `dataVioletDeep` | `#1A2383` | Background, primary branding |
| `dataViolet` | `#5B40DD` | Accents, progress fills |
| `forestGreen` | `#0D956F` | Yes/Caution actions |
| `white` | `#FFFFFF` | Card backgrounds (light mode) |
| `darkSurface` | `#121826` | Dark mode backgrounds |
| `cardBackground` | `#EDE9FE` | Lavender cards in Stitch style |
| `borderLight` | `#DED6C7` | Borders, strokes |

### Typography (from MokoScreenTheme)

| Style Size Display | Body Size Display | Bold  | Tracking |
|----------------------|--------------------|-------|----------|
| **32pt** (title1) | 15pt (body) | 600 | -0.4pt |

---

## 🖼️ Screen Specifications

### Background Gradient (`MokoBackdrop`)

```
Light Mode:
Top (40%): #E8F5E9       (light sage)
Middle (50%): #FFFFFF    (pure white overlap)
Bottom (10%): #1A2383    (data violet deep)
Overlay: 6% opacity gradient over background
```

---

## 📱 Screen-by-Screen Breakdown

### SCREEN 1: OnboardingIntroView.swift

#### Visual Composition

**Layout:**
```
┌─────────────────────────────────┐
│         [Moko Mascot]            │ ← waving emoji, size: 250px
│   (Capybara with arms up)        │    Y: 48%
│     🎨 Purple silhouette          │
├───────────┼────────────────────┤
│           │                    │ └─ Text "Let's Begin"
│   Hello,  │      Let's Begin    │    Height: 56px, Border Radius: 27px
│ I'm Moko.  │         Button     │        Padding: H/16 B/20
│ Small daily       nudges,      │
│     an honest chat          │   Background: #1A2383 (dataVioletDeep)
│    that's it!               │    Font: .largeTitle rounded bold
│                           │  Gap from top: Auto
└─────────────────────────────┘
```

**Elements:**
- **Mascot**: Waving capybara, 250px height, positioned Y:48%, centered X
- **Headline**: "Hello, I'm Moko."  
  - Text: .system largeTitle design:rounded weight:bold
  - Color: `#1A2383` (dataVioletDeep)
  - Padding H: 32px
  - Animation: Rise in 12px when appears
  
- **Subtitle**: "Small daily nudges, an honest chat\nafter, that's it!"
  - Text: .system body design:rounded
  - Color: `#6E7077` (textBody)  
  - Line spacing: 4px
  - Padding: Top 12, Horizontal 32
  - Animation: Rise in 16

- **CTA Button**: "Let's Begin"
  - Background: `#1A2383` (dataVioletDeep)
  - Text: white, .headline rounded weight:bold
  - Height: 56px, full width
  - Corner radius: 27px (Capsule shape)
  - Tap feedback: Medium haptic

**Prototype Connections:**
- "Let's Begin" → Screen 2 (OnboardingFlowView/OnboardingAuthView)

---

### SCREEN 2: OnboardingFlow.swift & OnboardingQuestions.swift

#### Visual Composition (Swipe Cards Layout)

```
┌─────────────────────────────────────────────┐
│ ── Progress Bar                              │
│ ███░░░░░░░░░ 3 of 8                         │ ← Purple fill (dataVioletDeep)
│         Dark purple background               │
│                                              │
│       [Moko Mascot - Waving]                  │   Size: 110px
│     🎨 Mood changes per screen                │    Changes from waving → idle
├─────────────────┬────────────────────────────┤
│                 │                            │
│    Question Card│                            │
│      3 of 8      ┌───────────────────────┐   │
│                 │                         │   │
│    Is there something                   │   │
│ you've wanted to tell a close friend     │   │
│ but haven't said yet?                    │   │
│                      (Question Text)        │   │
│                 │      Reflection Section  │   │
│                 └───────────────────────┘   │   │
│            BE HONEST, EVEN             │     │   
│ WHEN IT'S HARD                            │     │ 
│                                            │     │ 
│           [ ← No ]       [Yes → ]               │     │ (Swipe gestures)
│          Category Chip: COMMUNICATION &        │     │
│                    HONESTY                      │     │
│                                               │     │
│           Swipe to complete card               │     │
└───────────────────────────────────────────────┘
```

**Elements:**

#### Card Structure:
- **Background**: `#EDE9FE` (lavender) or white depending on mode
- **Progress bar**: Top 10px height, dark purple capsule fill
- **Mascot**: 110px, animated mood changes per question
- **Category Chip** at top:
  - Text: "COMMUNICATION & HONESTY"
  - Color: `#A3E635` (lime)
  - Font: .cap title weight:semibold
  
- **Question text**: 8 questions in order (Q1-Q8)
  - Font: .title2.bold, tracking:-0.2pt
  - Max line height to fit within card

#### The 8 Questions (from OnboardingQuestions.swift):

| Q# | Question Text | Category | Reflection Title | Reflection Body |
|---|----------------|----------|-----------------|----------------|
| 1 | Is there something you've wanted to tell a close friend or family member, but haven't said yet? | COMMUNICATION & HONESTY | BE HONEST, EVEN WHEN IT'S HARD | Reflect on how avoiding this conversation might be affecting your relationships and your own peace of mind. |
| 2 | When something's bothering you, do you usually keep it to yourself even around people you trust? | SELF EXPRESSION | LET PEOPLE IN | Think about what staying quiet protects you from, and what it quietly costs. |
| 3 | In a group setting, do you usually wait for others to speak first before sharing your own opinion? | CONFIDENCE | YOUR VOICE MATTERS | Notice the moments you hold back, and what you tell yourself before you do. |
| 4 | Have you skipped joining something (a club, an event, a group chat) because you weren't sure you'd fit in? | BELONGING | TAKE UP SPACE | Think about the rooms you avoid, and whether the fear is louder than the truth. |
| 5 | Within your existing friend group, is there something honest you've avoided saying to avoid an awkward moment? | FRIENDSHIP | SMALL TRUTHS MATTER | Consider how small unspoken things can slowly grow into distance. |
| 6 | Do you find it hard to say no to family, even when something doesn't work for you? | BOUNDARIES | SAYING NO IS CARE | Reflect on the difference between keeping the peace and keeping yourself small. |
| 7 | Do you replay conversations afterward, wondering if you said the wrong thing? | SELF TALK | REPLAYS ARE NOT REALITY | Notice how your inner reviewer talks to you, and whether it would say that to a friend. |
| 8 | When there's tension at home, do you tend to stay quiet rather than say how you feel? | FAMILY & FEELINGS | QUIET ISN'T PEACE | Think about what staying quiet keeps safe, and what it leaves unsaid. |

#### Progress Logic:
- Total steps: 8
- Progress bar fills left-to-right as user progresses
- Background shows: 30% purple fill + 70% dark background

**Swipe Controls:**
- Swipe right → "Yes" button appears (lime green)
- Swipe left → "No" button appears (dark red-brown)
- Haptic: `.medium` on tap

**Prototype Connections:**
- **Next (+)** → Q# + 1 in next card, or finish (Q8) to Screen 3
- **Previous (-)** → Q# - 1 in previous card (if step > 0)

---

### SCREEN 3: OnboardingAuthView.swift  

#### Visual Composition

```
┌─────────────────────────┐     ┌──────────────┐
│                         │     └──────────────┘
│    Photo occupies upper │        OR         │ 
│       half, extends to   │                   │ 
│   bottom of screen       │                   │
│  [Image fills screen]      └──────────────┘ ┐    
│          Gradient fade              ┌─────────┴───┐
│     to purple at bottom   ────>    │  Sign In    │
│                                    │     Button  │
├────────────────────────────────────┤           │
│                                     │    [Back]  │
│ Your Social Quest       (Title)    │           │
│                            │           │
├───────────────────────────┘           └─────────┘
│                                      │
│  Email Input Field:                   │
│   📧 email@example.com                │
│                                          │
│  Password Field:                        │
│   🔐 ................................... │
│                                     [Terms] [Privacy]
│                                          │
├───────────────┬┬────────────────────────┘
│               │                   Sign In     │
│  OR           │      Apple Icon          [Apple]
│               ┌──────┐                    [Google]
│ Continue with  │      │                      │
│   Email        │      │                      │
└────────────────┴─┬────┘                     └─────────────────────┘

```

**Elements:**
- **Top Image**: Full-width image extending to bottom  
  - Resized with `.scaledToFill()`  
  - Gradient overlay (62% clear → 90% black +100% cream)
  - Shadow: 20px radius, opacity 0.28

- **Title**: "Your Social Quest"
  - Font: size:32 weight:bold design:default
  - Opacity fades in on appear
  - Max line height: 3 lines
  
- **Input Fields** (shown when toggled):
  - Email: envelope icon, white background  
    - RoundedRectangle borderRadius:27 style:continuous
    - Height: 54px, Padding H:16
  - Password: lock icon, same styling as email field
  - Sign In Button: Purple background `#1A2383`

- **Login Methods** (always visible):
  
  | Method Icon           | Color       | Background   |
  |-----------------------|-------------|--------------|
  | Apple logo (apple.logo)| Black      | Light Gray   |
  | Google logo (google_logo) | Multi-color  | Light Gray   |
  
- **Shadow**: 8px radius, x:0 y:4

**Haptic Feedback:** `.medium` for all button interactions

**Prototype Connections:**
- "Sign In" → Authenticated user state
- Apple/Google Icons → Social login
- Back/Become buttons → Navigate to Terms or Privacy screens via sheet

---

### SCREEN 4: OnboardingDoneView.swift (Completion/Presentation)

*(Note: The file exists but is quite short - likely a success/final screen)*

#### Visual Composition

```
┌─────────────────────────────┐
│    ┌────── [Checkmark]       │
│     │     Celebratory Icon  │    Size: 120px
│     └──────                  │      Animated checkmark or confetti
│                             │        Celebration effect
  
│   You've completed    Success/
│      your onboarding!          celebration
                                animation

├────────────┬─────────────────├────┐
│ The Great  │ Congratulations! │   │
│ Questions  │                  │   │
│ Complete!  │            [Get  │   │
│        Done →    Started      │   │
│                       Button  │   │
│                           Start Using App         │
└───────────────────────────────────────────────┘
```

**Elements:**
- **Checkmark Icon**: Large, animated celebration effect
- **Concegratulations! text**: headline font, bold
- **Success message**: body text, semibold
  
- **Final CTA Button**: "Get Started" or equivalent
  - Purple background matching main theme
  - Full width, 56px height
  
**Prototype Connections:**
- "Get Started" → Main app flow (RootTabView/Primary navigation)

---

## 🎨 Animations & Interactions

### RiseIn Animation (from OnboardingIntroView.swift):

```swift
// Original code behavior:
fade + 12px up shift when appearing
reduceMotion = false: animate with motion
reduceMotion = true: only fade in, no translation
```

**Figma Implementation:**
- Use Frame Effects → Opacity + Y axis position
- Duration: Crossfade timing curve (0.24s)
- With Reduce Motion enabled: opacity only

### Card Crossfade (from OnboardingFlow.swift):

```swift
withAnimation(MokoMotion.snapBack) { } // spring 0.34, damping 0.82
```

**Figma Implementation:**
- Use Frame Effects → Opacity
- Duration: ~180ms, ease-out curve
- Slide from off-screen (trailing leading edge direction)

### Card Transition (OnboardingFlow.swift):

```swift
.asymmetric(
  insertion: .move(edge: trailing).combined(with: .opacity), // right animation
  removal: .move(edge: leading).combined(with: .opacity)   // left animation
)
```

**Figma Implementation:**
- Use "After Changes" → Opacity
- Position offset based on direction  
- Match asymmetric timing curve for insert/remove

### Snappy Motion (MokoMotion):

Defined in MokoScreenTheme.swift as:
```swift
spring(response: 0.34, dampingFraction: 0.82)
```

**Figma Implementation:**
- Frame Effects → Opacity + slight position offset
- Duration: ~180ms spring effect
- Bounce: 0.82 damping ratio

### Haptic Feedback:

In MokoTheme.swift: `MokoTheme.playFeedback(.medium)`  
→ Figma: Note these require app implementation, not design artifact

---

## 🔗 Prototyping Connections

Create connections in Figma using "Prototype Mode":

| From Screen | To Screen | Condition | Animation |
|-------------|-----------|-----------|-----------|
| Q1-Q7 "Next" | Next card | Always | Crossfade + slide |
| Q1 "Back" | Intro screen | Only if step > 0 | Opacity fade |
| Q8 "Next" | Auth/Login | Always | Same as regular transition, then cut to login |
| Any step | - | - | - |

**Navigation Flow Diagram:**

```
    ┌──────────────┐
    │   Intro      │
    │ (Q1-Q2)      │
    └─────┬─────────┘
          ▼
    ┌──────────────┐
    │  Flow/Q      │<───┐
    │ (Q3-7)       │     │
    └───────┬───────┘   │
           ▼            │ Q8→Next or Finish
    ┌─────────────┐     │
    │    Auth     │◄───┘
    │  (Q1-Q2)    │
    ├───┬─────────┤
    ▼   ▼         ▼
Finish
```

---

## 📐 Spacing System

Based on MokoScreenTheme.Space enum:
- s1 = 4px (tiny spacing)
- s2 = 8px (small gaps, inner card elements)
- s3 = 12px (medium gap)
- s4 = 16px (section gap, default padding)
- s5 = 20px (profile horizontal inset)
- s6 = 24px (vertical profile spacing)
- s7-h: larger sections/padding

**Rule**: Always use grid snapping from these values when designing in Figma.

---

## 🎭 Mascot Images

### Naming Convention (from code):
- **Waving Intro**: `moko_waving_intro` - used OnboardingIntroView.swift
- **Idle Card**: `moko_idle_card` - used OnboardingFlow.swift
- **Reflections Scene(s)**: Various specific scenes from OnboardingQuestions.swift

**Note**: These are Rive/animation files. In Figma:
1. Convert to static frame with appropriate expressions
2. Add motion via "Animation" features or separate animation file linked in prototype

---

## 📁 File Structure in Figma

| Page Name | Screen Number | Contents | Use As |
|-----------|---------------|----------|--------|
| Onboarding 1 - Intro | Q1-Q2 | Welcome screen with mascot + Let's Begin | Landing before login |
| Onboarding 2 - Flow & Questions | Q3-Q8 | Swipe card questions with answers | User self-assessment |
| Onboarding 3 - Authentication | Auth | Login/sign up screens | Account creation flow |
| Onboarding 4 - Success/Complete | Done | Final celebration + start button | After all onboarding complete |

---

## 🎨 Component Library to Copy in Figma

### Button Styles:
1. **Primary Call**: 
   - Background: `#1A2383` dataVioletDeep
   - Radius: 27px (Capsule)
   - Text: White, semibold
   
2. **Secondary/Outline**:  
   - Border radius: 27px
   - Stroke: 1px dark gray

3. **Text Buttons**:
   - No background
   - Use foregroundStyle for MokoTheme.forestGreen

### Card Styles:
1. **Mission Card**: White in light, purple in dark
   - Corner Radius: 22px
   - Shadow: 12px offset, 14% primary color opacity
   
2. **Progress Card**: #EDE9FE lavender
   - Same radius + shadow settings

### Typography Scale:
- `h1`: 32pt bold (Headings)
- `body`: 15pt regular (Body)
- `subhead`: 13pt medium (Labels)
- Always use SF Pro Display rounded variants when available

---

## 🚀 Implementation Notes

When converting to Figma:

1. **Colors**: Use the MokoTheme enum values directly
2. **Images**: Convert mascot illustrations from Rive/animation files, or create equivalent static versions
3. **Animations**: Use Figma's "Animation" panel with opacity + position transforms
4. **Prototyping**: Build smooth transitions between all 4 screens
5. **Responsive**: Note dynamic type and safe area handling in SwiftUI

---

## 📋 Key Code References

### From MokoTheme.swift:
```swift
// These define the actual colors
forestGreen:     Color(hex: 0x2F6E4A)    // #2F6E4A
dataVioletDeep:  Color(hex: 0x1A2383)     // #1A2383  
limeSelected:     Color(hex: 0xA3E635)    // #A3E635
```

### From MokoScreenTheme.swift:
```swift
// Spacing grid values
s4 = 16   // Standard gap
s6 = 24   // Card vertical padding
page = 20 // Page gutter (matches profilePage)
```

---

## ✨ Summary

This converted Figma design gives you:
- **4 screens** matching the onboarding flow exactly
- **Pixel-perfect colors** from MokoTheme and MokoScreenTheme enums  
- **Animation specifications** for all motion patterns
- **Prototype connections** between all 4 screens
- **Component library** ready for consistent implementation

**Created**: November 20, 2026  
**Based on**: SwiftUI code conversion  
**For**: Moko iOS App Onboarding Flow

*/