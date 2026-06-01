app_name = "next_js"
app_title = "Next Js"
app_publisher = "Nitish"
app_description = "this is next js app for testing the setup"
app_email = "devlprnitish@gmail.com"
app_license = "mit"

# Proxy Next.js through Frappe — routes /frontend and /_next to port 3000
page_renderer = ["next_js.proxy.NextJSProxyRenderer"]

# Apps
# ------------------

# required_apps = []

# Each item in the list will be shown as an app in the apps page
# add_to_apps_screen = [
# 	{
# 		"name": "next_js",
# 		"logo": "/assets/next_js/logo.png",
# 		"title": "Next Js",
# 		"route": "/next_js",
# 		"has_permission": "next_js.api.permission.has_app_permission"
# 	}
# ]

# Includes in <head>
# ------------------

# include js, css files in header of desk.html
# app_include_css = "/assets/next_js/css/next_js.css"
# app_include_js = "/assets/next_js/js/next_js.js"

# include js, css files in header of web template
# web_include_css = "/assets/next_js/css/next_js.css"
# web_include_js = "/assets/next_js/js/next_js.js"

# include custom scss in every website theme (without file extension ".scss")
# website_theme_scss = "next_js/public/scss/website"

# include js, css files in header of web form
# webform_include_js = {"doctype": "public/js/doctype.js"}
# webform_include_css = {"doctype": "public/css/doctype.css"}

# include js in page
# page_js = {"page" : "public/js/file.js"}

# include js in doctype views
# doctype_js = {"doctype" : "public/js/doctype.js"}
# doctype_list_js = {"doctype" : "public/js/doctype_list.js"}
# doctype_tree_js = {"doctype" : "public/js/doctype_tree.js"}
# doctype_calendar_js = {"doctype" : "public/js/doctype_calendar.js"}

# Svg Icons
# ------------------
# include app icons in desk
# app_include_icons = "next_js/public/icons.svg"

# Home Pages
# ----------

# application home page (will override Website Settings)
# home_page = "login"

# website user home page (by Role)
# role_home_page = {
# 	"Role": "home_page"
# }

# Generators
# ----------

# automatically create page for each record of this doctype
# website_generators = ["Web Page"]

# automatically load and sync documents of this doctype from downstream apps
# importable_doctypes = [doctype_1]

# Jinja
# ----------

# add methods and filters to jinja environment
# jinja = {
# 	"methods": "next_js.utils.jinja_methods",
# 	"filters": "next_js.utils.jinja_filters"
# }

# Installation
# ------------

# before_install = "next_js.install.before_install"
after_install = "next_js.setup.after_install"
after_migrate = "next_js.setup.after_migrate"

# Uninstallation
# ------------

# before_uninstall = "next_js.uninstall.before_uninstall"
# after_uninstall = "next_js.uninstall.after_uninstall"

# Integration Setup
# ------------------
# To set up dependencies/integrations with other apps
# Name of the app being installed is passed as an argument

# before_app_install = "next_js.utils.before_app_install"
# after_app_install = "next_js.utils.after_app_install"

# Integration Cleanup
# -------------------
# To clean up dependencies/integrations with other apps
# Name of the app being uninstalled is passed as an argument

# before_app_uninstall = "next_js.utils.before_app_uninstall"
# after_app_uninstall = "next_js.utils.after_app_uninstall"

# Build
# ------------------
# To hook into the build process

after_build = "next_js.build.after_build"

# Desk Notifications
# ------------------
# See frappe.core.notifications.get_notification_config

# notification_config = "next_js.notifications.get_notification_config"

# Permissions
# -----------
# Permissions evaluated in scripted ways

# permission_query_conditions = {
# 	"Event": "frappe.desk.doctype.event.event.get_permission_query_conditions",
# }
#
# has_permission = {
# 	"Event": "frappe.desk.doctype.event.event.has_permission",
# }

# Document Events
# ---------------
# Hook on document methods and events

# doc_events = {
# 	"*": {
# 		"on_update": "method",
# 		"on_cancel": "method",
# 		"on_trash": "method"
# 	}
# }

# Scheduled Tasks
# ---------------

# scheduler_events = {
# 	"all": [
# 		"next_js.tasks.all"
# 	],
# 	"daily": [
# 		"next_js.tasks.daily"
# 	],
# 	"hourly": [
# 		"next_js.tasks.hourly"
# 	],
# 	"weekly": [
# 		"next_js.tasks.weekly"
# 	],
# 	"monthly": [
# 		"next_js.tasks.monthly"
# 	],
# }

# Testing
# -------

# before_tests = "next_js.install.before_tests"

# Extend DocType Class
# ------------------------------
#
# Specify custom mixins to extend the standard doctype controller.
# extend_doctype_class = {
# 	"Task": "next_js.custom.task.CustomTaskMixin"
# }

# Overriding Methods
# ------------------------------
#
# override_whitelisted_methods = {
# 	"frappe.desk.doctype.event.event.get_events": "next_js.event.get_events"
# }
#
# each overriding function accepts a `data` argument;
# generated from the base implementation of the doctype dashboard,
# along with any modifications made in other Frappe apps
# override_doctype_dashboards = {
# 	"Task": "next_js.task.get_dashboard_data"
# }

# exempt linked doctypes from being automatically cancelled
#
# auto_cancel_exempted_doctypes = ["Auto Repeat"]

# Ignore links to specified DocTypes when deleting documents
# -----------------------------------------------------------

# ignore_links_on_delete = ["Communication", "ToDo"]

# Request Events
# ----------------
# before_request = ["next_js.utils.before_request"]
# after_request = ["next_js.utils.after_request"]

# Job Events
# ----------
# before_job = ["next_js.utils.before_job"]
# after_job = ["next_js.utils.after_job"]

# User Data Protection
# --------------------

# user_data_fields = [
# 	{
# 		"doctype": "{doctype_1}",
# 		"filter_by": "{filter_by}",
# 		"redact_fields": ["{field_1}", "{field_2}"],
# 		"partial": 1,
# 	},
# 	{
# 		"doctype": "{doctype_2}",
# 		"filter_by": "{filter_by}",
# 		"partial": 1,
# 	},
# 	{
# 		"doctype": "{doctype_3}",
# 		"strict": False,
# 	},
# 	{
# 		"doctype": "{doctype_4}"
# 	}
# ]

# Authentication and authorization
# --------------------------------

# auth_hooks = [
# 	"next_js.auth.validate"
# ]

# Automatically update python controller files with type annotations for this app.
# export_python_type_annotations = True

# default_log_clearing_doctypes = {
# 	"Logging DocType Name": 30  # days to retain logs
# }

# Translation
# ------------
# List of apps whose translatable strings should be excluded from this app's translations.
# ignore_translatable_strings_from = []

