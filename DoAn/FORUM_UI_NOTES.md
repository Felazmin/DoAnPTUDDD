> Cập nhật 26/11/2026: trong chế độ API, diễn đàn, hội nhóm và hỗ trợ đã dùng
> dữ liệu máy chủ. Xem [ENGAGEMENT_API.md](ENGAGEMENT_API.md). Nội dung cũ dưới đây
> mô tả thiết kế và bản demo cục bộ; không suy ra chat, chia tiền hoặc mọi trường
> dữ liệu ảnh/hoạt động nhóm đã được chuyển sang API.

# Customer Forum UI

Entry: customer > Explore > Forum. Invitations open Cost & Schedule; tournament registration opens Tournament Detail, then the existing registration form and ticket workflow.

Search reads public posts, public groups, demo chat contacts and available events. No invented likes, comments, member names or totals are displayed.

Current data uses fixed event fees, one event session and doubles teams. It does not provide a shared rental pool, multi-day tournament agenda, insurance, friend requests, or a full-refund guarantee. The screens do not claim those unsupported features. Player suggestions open existing demo chats.

The calendar uses Flutter CalendarDatePicker and SDK Vietnamese localization. Navigation selects Explore; Account screens retain their original selected tab.

## Illustration

Asset: `assets/figma/badminton-event-demo.png`. Generated with the built-in ImageGen tool; labeled illustrative in the UI, not a photograph of a real event.

Prompt: Generate a wide landscape editorial sports photograph for a Vietnamese amateur badminton tournament demo app. Bright indoor badminton hall, a doubles match with four adult amateur Asian players in athletic clothes, visible badminton rackets, shuttlecock and regulation badminton net, clear green badminton court and court markings, a small crowd in distant bleachers. Camera at sideline court level, natural bright lighting, realistic and sharp. Wide 16:9 composition, players centered so image works in mobile full-width crop. No text, no branding, no watermark. This is illustrative demo media, not a real event photo.
