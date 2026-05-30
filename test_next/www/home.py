import frappe
from test_next.page_context import get_context, no_cache  # noqa: F401


@frappe.whitelist(methods=["POST"], allow_guest=True)
def get_context_for_dev():
	if not frappe.conf.developer_mode:
		frappe.throw("This method is only meant for developer mode")
	from test_next.page_context import get_boot
	return get_boot()
