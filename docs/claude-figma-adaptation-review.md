## Design Critique: Management Dashboard (Figma Community reference) → EduLearn Teacher/Admin

*This is based on a visual look at the shared canvas, not on its layers. I'm not giving exact measurements, and I haven't confirmed the license or export rights.*

### Overall Impression
**What I saw:** It's a calm, card-based layout with a clear focal banner and a steady three-column flow. **Takeaway for EduLearn:** borrow the layout rhythm and density. Don't borrow its content model. Its sample widgets (project progress, events, an activity feed) suggest data EduLearn doesn't have.

### Teacher/Admin Mapping (proposed)
| Reference zone | Teacher | Admin |
|---|---|---|
| Welcome banner | Greeting plus counts for today's classes and submissions to review | Greeting plus pending requests count |
| Project Statistics rows | Class rows: name, roster avatars, next due item. Progress ring only where real learning-progress data exists | Class overview rows with teacher avatar |
| Mini calendar | Upcoming work dates from assignments | **Leave it out.** There's no school-wide calendar feed. Use an Approvals/Tasks list instead |
| Activity feed | Recent submissions to review | Pending teacher/class requests |
| Line chart + Events | Real grade charts (empty state when there's no data) plus announcements | Grade performance plus teacher roster |
| Top search | Keep the current scoped search. A global search box only ships once a real cross-entity query exists | Same |

### Usability
| Finding | Severity | Recommendation |
|---|---|---|
| A global search bar promises a feature that isn't implemented | 🔴 | Label it with its scope ("Search my classes") or leave it out |
| Progress rings blur learning progress with school grades | 🔴 | Use rings for learning progress only, and show grades in separate, labeled charts |
| Charts/calendar look "full" in the mockup, but real metrics can be empty | 🟡 | Design empty states first ("No graded work yet"). Never draw placeholder points |
| A collapse arrow alone may not work by keyboard | 🟡 | Make it a real button with `aria-expanded`, a visible focus ring, and an overlay on tablet |
| The decorative calendar illustration takes up space above real tasks | 🟢 | Shrink it on teacher views, or swap it for actionable counts |

### Visual Hierarchy
- **What draws the eye first:** the banner. That's right, as long as it carries action counts rather than decoration.
- **Reading flow:** banner → center rows → right rail → bottom chart. Put "Submissions to review" (teacher) or "Pending requests" (admin) in the right rail, near the top.
- **Emphasis:** the reference uses soft color evenly. EduLearn should save its strongest accent for urgent items.

### Consistency
| Element | Issue | Recommendation |
|---|---|---|
| Color | Reference uses sage/blue on a warm off-white | Map to cream `#FBF7EE` canvas, white cards, sage `#DEF5E5` banner, primary `#1B6D47` accents. Keep the dark green `#1D5538` sidebar rather than switching to the light one |
| Gold | Easy to misuse as text | Use `#FFCE42` only as a fill behind ink `#1B2420` text. Gold on white fails contrast |
| Typography | Reference uses Poppins | Keep the current app font unless you decide on a type change. Copy the weight steps (regular/medium/semibold) instead |
| Semantic accents | Reference blue | Keep the existing blue/purple/amber semantic roles. Don't add new ones |

### Accessibility
- **Contrast:** ink on cream, white or sage passes comfortably. Primary green on white should pass for normal text, but check it at small sizes. Light grey meta text in the reference probably doesn't pass, so darken it.
- **Targets:** due tags and avatar stacks look small. Interactive items need at least about 44px hit areas.
- **Readability:** rings and charts need numeric text labels and text alternatives. Mark the illustration as decorative (`alt=""`).

### What Works Well
- The compact title row and generous card spacing make a dense dashboard feel calm.
- Each row bundles status, people and deadline, which suits class rows well.
- The subtle borders and shadows already match EduLearn's cream/white palette.

### Risks
- Rebuilding widgets to fit the mockup could disturb auth, routing, class filters, roster IDs or server grading. This should be a restyle of presentation only.
- Activity feeds could leak teachers' draft work. Show only published or submitted items.
- Copying the reference too closely could raise licensing questions with the Community file.

### Priority Recommendations
1. **Restyle the existing widgets into this layout's grid, without new data sources.** Banner, center class rows and a right rail, all fed by current provider data. Map every slot to a real widget and drop the unmapped ones (calendar for admins, global search). It's low risk and gives the biggest visual gain.
2. **Build empty, loading and role states before the polished ones.** Charts, rings and feeds each need a truthful empty state. Learning progress and grades stay visually separate, and drafts stay private.
3. **Harden the sidebar and its tokens.** Keep the green sidebar with a pill selection style, make collapse keyboard-accessible with a tablet overlay, and define gold-as-fill and a darker meta-text token before rollout.

This is a reference for selective adoption, not a case for replacing the whole app.
