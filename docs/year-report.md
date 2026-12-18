# 星图年报

A once-a-year look back at the user's own atlas, as a full-screen story (web, iOS, Android). Inspired by
year-in-review stories (big type, one idea per page, a shareable summary), but every page is about accounts
and identities, not music. Implementations: `yearReport()` in app.js, `YearReport` in native/YearReport.swift,
`YearReports` in android/.../YearReportModel.kt (+ YearReportTest). Keep the three in step.

## Privacy

- Reads only the data on the device / in the browser; nothing is uploaded or synced.
- Sample data (`demo: true`) never counts.
- Identities are shown by their label, else the masked value (same as the cards); 隐藏用户名 hides labels too.
  The share image never has a full email, number, QQ or 微信号.

## Which year

- January: last year. Any other month: this year.
- Entry: 设置 / 更多 › 「<year> 星图年报」.
- Invitation: Dec 1 – Jan 31, once per report year, with ≥ 3 real accounts, a toast 「你的 <year> 星图年报生成好了 · 去看看」
  takes the place of the weekly 小提示 (after the 应用锁 tip, which still wins).

## Numbers (all from `Account.createdAt`, local time)

| field | rule |
| --- | --- |
| added | accounts created in the year |
| total | all real accounts |
| identitiesUsed | distinct identities on the year's accounts |
| firstEver | earliest account of any year; daysTogether = days from its date to today (Dec 31 for a past year) |
| firstOfYear / lastOfYear | earliest / latest of the year |
| topIdentities | identities with ≥ 1 account, by year count, then total, then card order; top 5 |
| months / busiestMonth | per-month counts; first month with the max |
| busiestDay | the day with the most, earliest on a tie; shown when ≥ 2 |
| streak | longest run of consecutive days with an addition |
| lateNight | added 22:00–04:59, the latest counted from 22:00 |
| cats | the year's categories by count, ties in the user's category order |
| heavy | the identity carrying the most accounts overall, when ≥ 8 (星图体检 page) |

## 年度关键词

No accounts this year → 安静的一年. Tie at the top with ≥ 3 categories, or 其他 on top → 多面星图.
Otherwise by the top category: 社交 社交恒星, 购物 剁手星云, 支付金融 理财星座, 开发 代码行星, AI AI 探路者,
娱乐 追剧星球, 游戏 游戏宇宙, 出行 漫游彗星, 生活 生活家, 工具 效率卫星, 加密 链上旅人; a custom category → 「<名>星人」.

## Pages (skipped when they have nothing to say)

封面 → 这一年 → 时间线 → 年度主力身份 → 最忙的时候 → 一些小事 (深夜 / 连续) → 年度关键词 → 星图体检 → 我的 <year> (share image).
Empty atlas: 封面 → 星图还空着.
Tap right two thirds / swipe left = next, left third / swipe right = back. Reduce Motion: no entrance animation, still stars.
