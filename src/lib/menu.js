// The account menu for each kind of user (v0.12, Rules R24.5). Short for everyone except the Superadmin: a busy owner or
// manager sees only their dashboard, requests, profile and messages. Sections, price list and the rest are on the dashboard.
import { isTeam } from './platform.js';
import { canOpen } from './offerings.js';

const SECTIONS = [['grow', 'trending_up', 'Grow Service'], ['run', 'precision_manufacturing', 'Run Service'], ['visibility', 'visibility', 'Visibility Service'], ['finance', 'account_balance', 'Finance Service']];

const SHOW_MORE_MENU = false;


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
    // One Services group holding the sections the business can open (v0.14.3, R28.2); it opens with a tap
    ...(() => {
      const items = SECTIONS.filter(([k]) => canOpen(user, k) && (user.access ? (user.access.pillars || []).includes(k) : true)).map(([k, icon, label]) => ({ to: `/${k}`, icon, label }));
      return items.length ? [{ group: 'Services', icon: 'widgets', items }] : [];
    })(),
    { to: '/my-requests', icon: 'assignment', label: 'My Requests' },
    // Hidden for now (R26.7): Quote Requests and My Profile Page. Their pages still work; set SHOW_MORE_MENU to show them.
    ...(SHOW_MORE_MENU && seller ? [{ to: '/quotes', icon: 'request_quote', label: 'Quote Requests' }] : []),
    ...(SHOW_MORE_MENU ? [{ to: '/business', icon: 'badge', label: 'My Profile Page' }] : []),
    msgs, support, settings,
  ];
}
