import frappe
import frappe.sessions


@frappe.whitelist()
def get_csrf_token():
    """Return the CSRF token for the current session.
    Used by Next.js server-side route handlers before making mutating API calls."""
    return frappe.sessions.get_csrf_token()


@frappe.whitelist()
def create_user(first_name: str, email: str, last_name: str = "", password: str = ""):
    

    if not first_name.strip():
        frappe.throw("First name is required", frappe.MandatoryError)

    if not email.strip():
        frappe.throw("Email is required", frappe.MandatoryError)

    if frappe.db.exists("User", email.strip()):
        frappe.throw(f"User with email {email} already exists", frappe.DuplicateEntryError)


    user = frappe.new_doc("User")
    user.first_name = first_name.strip()
    user.last_name = last_name.strip()
    user.email = email.strip()

    if password.strip():
        user.new_password = password.strip()
        user.send_welcome_email = 0
    else:
        user.send_welcome_email = 1
    try:
        user.insert()
        frappe.db.commit()
    except Exception as e:
        raise

    result = {
        "name": user.name,
        "full_name": user.full_name,
        "email": user.email,
        "enabled": user.enabled,
    }
    return result
