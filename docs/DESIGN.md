# Design

## 1. Inspiration (Awwwards)

Fintech and money work recognised on Awwwards. These are mostly marketing sites; we borrow their *visual language*, not their layouts:

| Reference | Recognition | What we borrow |
|---|---|---|
| Cleo AI (OddCommon) | Site of the Day, May 2026 | Conversational, playful tone; money talk that feels human |
| Razorpay Sprint 26 (Razorpay Design) | Site of the Day, May 2026 | Indian fintech confidence; bold type, strong colour blocks |
| Jeton (Bürocratik) | Site of the Day + Product Honors, Jan 2025 | Big vivid colour fields, punchy numerals |
| Cash App Fall Release (index) | Honorable Mention, Mar 2026 | High-contrast accent on dark, chunky display type |
| Keytom | Honorable Mention, Sep 2025 | Minimal fintech, generous whitespace |
| FacilPay | Honorable Mention, Dec 2025 | Payments that "feel like texting": chat-like flows |
| Magic Receipt | Honorable Mention, Feb 2026 | Receipt/expense capture as a delightful moment |
| Rollie — Spending Tracker (Awwwards inspiration element) | Featured element | Rolling-number micro-interactions |

Recurring 2025–26 trends across these: **bento-grid cards**, **oversized numerals**, **one loud accent colour**, **editorial serif + grotesk pairings**, **soft 3D/grain textures**, **chat-like flows**.

## 2. Directions

Three directions, each combining several references. See the design canvas.

### A — "Khata" (warm editorial)
Paper-and-ink ledger. Off-white paper, near-black ink, saffron accent, serif display numerals, hairline rules like an old khata book. Calm, premium, very Indian.
- Paper `#F3EEE3` · Ink `#1B1A17` · Saffron `#E2711D` · Leaf green `#2F7D4F` · Rule `#D9D1C1`
- Display: *Instrument Serif* · UI: *Inter Tight*

### B — "Night Mint" (bold dark bento)
Dark bento grid with one electric lime accent, huge grotesk numbers, dense and fast. Feels like Cash App / Jeton.
- Bg `#0C0D0C` · Card `#17191A` · Lime `#CDF24B` · Coral `#FF6B4A` · Text `#F2F2EE`
- Display + UI: *Space Grotesk*, with *JetBrains Mono* for amounts in lists

### C — "Faces" (friendly, people-first)
Light, soft pastel bento with avatars front and centre, chat-bubble dues, rounded everything. Feels like Cleo / FacilPay.
- Bg `#F5F3FF` · Card `#FFFFFF` · Violet `#6B4EFF` · Peach `#FFB38A` · Mint `#7ED8B2` · Ink `#16131F`
- Display + UI: *Bricolage Grotesque*

### D — "Mono" (black & white, smart-home panel)
Based on a user-supplied reference: a dark smart-home AC control panel. Pure black ground with near-black rounded panels, hairline grey borders, soft inner highlights, white pill toggles, and B-style weekly bar charts in warm grey with today's bar in white (the reference's slider was dropped as unnecessary). Monochrome only: no hue accent; emphasis comes from white versus grey.
- Ground `#000000` · Panel `#0B0B0B` · Tile `#0F0F0F` · Border `#222222` · Divider `#1C1C1C`
- Text `#F4F4F2` · Secondary `#C8C8C4` · Muted `#8C8C89`
- Warm grey (chart bars/toggle fill) `#6E6A64 → #2E2C2A` · Today/highlight bar `#FFFFFF → #CFCFCB` · Knob/primary button `#FFFFFF → #D9D9D6`
- Radius: panels 30, cards 24, tiles 18, pills full
- Font: *Barlow* (DIN-like numerals), weights 400/500/600
- Since colour can't signal state, money in vs out is shown by sign (+/−) and weight (in = semibold), never by colour alone.

## 3. Chosen direction

**Leaning D — Mono** (user prefers black & white). Final tokens go here and in `lib/ui/tokens.dart` once confirmed.

## 4. Fixed across all directions

- 8-pt spacing grid; touch targets ≥ 48 dp
- Amounts use tabular figures; out = default ink, in = green, owed-to-me = accent
- ₹ formatting in the Indian system: `₹1,25,000`
- Light + dark themes for whichever direction wins
- Motion: numbers roll on change; cards spring in; nothing over 300 ms
