import frappe
from frappe.utils import get_system_timezone

no_cache = 1


def get_context(context=None):
	csrf_token = frappe.sessions.get_csrf_token()
	ctx = context if context is not None else frappe._dict()
	ctx.boot = get_boot()
	ctx.boot.csrf_token = csrf_token
	return ctx


def get_boot():
	return frappe._dict(
		{
			"frappe_version": frappe.__version__,
			"site_name": frappe.local.site,
			"read_only_mode": frappe.flags.read_only,
			"system_timezone": get_system_timezone(),
		}
	)
