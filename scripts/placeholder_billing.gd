extends Node

## v1 billing stand-in. No store SDK is linked and nothing is charged.
## A later Google Play Billing build can replace this autoload and keep
## list_products() and purchase(product_id). Repair scenes must not call it.

const PRODUCTS := [
	{
		"id": "remove_ads",
		"title": "Remove Ads",
		"blurb": "Reserved for later. This version never shows ads.",
	},
	{
		"id": "device_pack",
		"title": "Device pack",
		"blurb": "More gadgets can be added here later.",
	},
	{
		"id": "skin_pack",
		"title": "Skin pack",
		"blurb": "Bench colors can be added here later.",
	},
]


func list_products() -> Array:
	return PRODUCTS.duplicate(true)


func purchase(product_id: String) -> Dictionary:
	var known := false
	for product in PRODUCTS:
		if str(product.get("id", "")) == product_id:
			known = true
			break
	return {
		"ok": false,
		"charged": false,
		"product_id": product_id,
		"message": "Coming soon. Nothing was charged." if known else "Unknown product. Nothing was charged.",
	}
