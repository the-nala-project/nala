-- The Nala Project: migration 53 — Class Market Report product (business/CLASS_MARKET_REPORT.md).
-- Bought for one class: member.purchase.hull_id holds the design's entity id. Price: BJ creates it in Stripe and sets
-- stripe_price_id (until then the public buy box answers "not open yet").
INSERT INTO member.product (product, title, kind, note)
VALUES ('market_1', 'Class Market Report, 1 class', 'one_time', 'asking prices by decade and over time, movement, comparables, supply; per edition')
ON CONFLICT (product) DO NOTHING;
