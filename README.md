# appliances

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Bohol delivery fees

The admin workspace includes a **Delivery Fees** page backed by the existing
`public.delivery_rates` table. It updates only the selected municipality's
`delivery_fee`; existing order delivery municipality and fee snapshots are not
modified.

Access requires the configured admin user ID and the trusted Supabase Auth
`app_metadata.role` claim to equal `admin`. Set that claim through a trusted
server-side process or the Supabase dashboard, not from client-editable
`user_metadata`. The authenticated admin role must retain the existing
`delivery_rates` row-level security permissions for reading and updating rates.
No service-role key or database migration is needed in this Flutter client.

The administrator's selected workspace palette and light/dark appearance are
applied through the shared Material theme, including cards, navigation,
buttons, input fields, icons, and dashboard accents. The palette selection is
saved locally on the administrator's device.

### Delivery shipping promotions

Run or rerun [`delivery_promotions.sql`](./delivery_promotions.sql) in the
Supabase SQL editor after the existing `public.delivery_rates` table is
available. The Delivery Fees page can create free-shipping or percentage-off
promotions for selected municipalities or all municipalities, schedule their
start and end date/time, and remove them early. Percentage discounts are
applied to each municipality's own base fee. Promotions are stored separately
from the base rates, so the base fee is automatically used again when an offer
expires. The promotions panel is collapsible; expand it to edit or remove
individual promotions, or use **Delete all promotions** to bulk-remove all
saved offers after confirmation.
The SQL migration creates `public.effective_delivery_rates`, which exposes each
municipality's current effective `delivery_fee`, its `original_delivery_fee`,
and promotion details when an offer is active. Customer checkout must query
this view and save the returned effective fee as the order's delivery-fee
snapshot. Ensure customers have read access to the underlying
`public.delivery_rates` rows; the view uses `security_invoker` and respects
that table's row-level security.

## Customer messages

The admin workspace includes a **Customer Messages** inbox backed by
`public.support_messages`. It groups messages by `user_id`, displays the
`body` and `created_at` fields, and treats messages where `sender_id` equals
`user_id` as customer messages. Opening a conversation marks unread customer
messages with `read_at`. Configure Supabase row-level security so authenticated
admins can select and update the intended `support_messages` rows, and enable
Realtime for the table to receive new messages while the inbox is open. Admin
replies are inserted into the same table with the authenticated admin's ID as
`sender_id`; allow that insert through the table's row-level security policy.

## Discounts interface

The admin workspace includes a **Discounts** interface modeled on the product
promotion workflow. The product list, prices, stock, images, and category filter
load from `public.products`, so the page follows the catalog managed in
**Products**. Run [`announcements.sql`](./announcements.sql) before
[`discounts.sql`](./discounts.sql) in the Supabase SQL editor. The latter
creates `public.product_discounts`, its admin/customer row-level security
policies, and the `public.active_product_discounts` view. Admin-created,
updated, paused, and removed discounts are persisted in Supabase. New enabled
discounts and discounts paused by an admin create a sale announcement and an
unread `public.user_notifications` row for each non-admin account. Discounts
that expire by date are announced by a daily `pg_cron` job; ensure the
`pg_cron` extension is available in the Supabase project before running the
discount SQL. The active view joins discounts to current product prices and
exposes `sale_price` to the customer app; query `active_product_discounts` when
loading products and match rows by `product_id`. Customers may read only enabled
discounts whose date window includes the current date. The view uses
`security_invoker`, so the customer app also needs its existing read access to
`public.products`. For example, the customer app can load current offers using:

```dart
final activeDiscounts = await supabase
    .from('active_product_discounts')
    .select('product_id, discount_type, discount_value, original_price, sale_price');
```

Join each result to its catalog product by matching `product_id` to `products.id`
and display `sale_price` in place of the regular price when a matching offer is
present. The admin app and customer app must use the same Supabase project.

## Order status notifications

When an admin successfully changes an order status, the admin workspace adds an
unread row to `public.user_notifications` for the order's `user_id`. The
notification includes the status, order reference, and `order_status` type.
Configure row-level security to allow authenticated admins to insert these
notifications, and ensure the customer app reads `user_notifications` for the
signed-in user's `user_id`.

## Customer announcements

The admin workspace includes an **Announcements** page for publishing general
news, sales, and new-product updates. Before using it, run
[`announcements.sql`](./announcements.sql) in the Supabase SQL editor. The
`publish_announcement` database function checks the trusted
`app_metadata.role = 'admin'` claim and the configured admin user ID, then
creates an announcement and one unread `user_notifications` row for each
non-admin Auth account. The function returns the number of customer accounts
notified. It intentionally uses a database function so the admin client never
needs permission to enumerate `auth.users`.

In the customer-facing app, load notifications from
`public.user_notifications` using the signed-in user's ID and display
`title`, `body` or `message`, `notification_type`, `type`, `created_at`, and
`is_read`. Announcement notifications set `body` and `message` to the
announcement text, and both `notification_type` and `type` to `announcement`
for compatibility with existing notification schemas. Mark a notification
read by updating `is_read` to `true` and setting `read_at`. Enable Supabase
Realtime for `announcements` to keep the admin history live and for
`user_notifications` if customer notification lists should update immediately.
This repository contains the admin app; the customer-facing app must implement
the described read/display behavior to show these notifications to customers.

## Promotional banners

Run [`banners.sql`](./banners.sql) in the Supabase SQL editor to create the
`public.promotional_banners` table and public `promotional-banners` image
bucket. The admin **Notifications** page then supports uploading and removing
PNG, JPG, or WebP banner images with a title. Uploads are checked to be within
1% of a 45:11 aspect ratio. The **Saved banners** folder lists banner titles;
select a title to preview its image. The migration permits only the configured admin user with the
trusted `app_metadata.role = 'admin'` claim to upload or remove banners; banner
rows and image URLs are readable by customer accounts.

In the customer-facing app, query
`public.promotional_banners` with
`select('title, image_path, created_at').order('created_at', ascending: false)`,
then resolve each path with
`supabase.storage.from('promotional-banners').getPublicUrl(imagePath)`.
Display images in a 45:11 aspect-ratio container. This repository contains the
admin app only, so the customer-facing app must implement that query and
display to show the banners to customers.
