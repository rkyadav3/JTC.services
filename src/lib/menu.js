// The account menu for each kind of user (v0.12, Rules R24.5). Short for everyone except the Superadmin: a busy owner or
// manager sees only their dashboard, requests, profile and messages. Sections, price list and the rest are on the dashboard.
import { isTeam } from './platform.js';


export function menuFor(user, unread = 0) {
  if (!user) return [];
  const msgs = { to: '/messages', icon: 'forum', label: unread ? `Messages (${unread})` : 'Messages' };
  const meet = { to: '/meetings', icon: 'videocam', label: 'Meetings' };
  const support = { to: '/support', icon: 'support_agent', label: 'Support' };
  const settings = { to: '/profile', icon: 'manage_accounts', label: 'Profile & Settings' };
  const group = { to: '/businesses', icon: 'hub', label: 'The JTC Group' };
  // Only the Superadmin keeps the long menu (Rules R24.5). Everyone else gets a short one; the dashboard carries the rest.
  if (user.role === 'superadmin') {
    return [
      { head: 'Run the portal' },
      { to: '/admin', icon: 'admin_panel_settings', label: 'Operations Center' },
      { to: '/admin?tab=members', icon: 'how_to_reg', label: 'Members & Joining' },
      { to: '/home', icon: 'apps', label: 'Portal Home' },
      { to: '/offerings-list', icon: 'grid_view', label: 'All Offerings' },
      { to: '/pricing', icon: 'sell', label: 'Price List (MRP)' },
      { to: '/marketplace', icon: 'storefront', label: 'Partner Solutions' },
      { to: '/pines', icon: 'engineering', label: 'Jaipur Technology Listings' },
      group,
      { head: 'Talk' }, msgs, meet, settings,
    ];
  }
  if (isTeam(user)) {
    return [
      { to: '/admin', icon: 'admin_panel_settings', label: 'Operations Center' },
      { to: '/admin?tab=members', icon: 'how_to_reg', label: 'Members & Joining' },
      msgs, meet, settings,
    ];
  }
  if (user.role === 'partner') return [{ to: '/partner', icon: 'account_balance', label: 'Partner Portal' }, msgs, support, settings];
  if (!['customer', 'provider'].includes(user.role)) return [settings];
  const seller = user.role === 'provider';
  return [
    ...(user.access?.advanced ? [{ to: '/advanced', icon: 'workspace_premium', label: 'Advanced (for you)' }] : []),
    { to: '/dashboard', icon: 'space_dashboard', label: seller ? 'Provider Dashboard' : 'My Dashboard' },
    ...(seller ? [{ to: '/quotes', icon: 'request_quote', label: 'Quote Requests' }] : []),
    { to: '/my-requests', icon: seller ? 'shopping_bag' : 'assignment', label: seller ? 'My Purchases & Requests' : 'My Requests' },
    { to: '/business', icon: 'badge', label: 'My Profile Page' },
    msgs, support, settings,
  ];
}
