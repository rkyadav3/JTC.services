// The account menu for each kind of user (v0.10, Rules R22.3). Grouped under short headings so the list is quick to scan.
// Clients and sellers also differ by their kind of business: an engineer is not offered "Request an Engineer",
// and the "start selling" link goes to the console that fits them (services or products).
import { isTeam } from './platform.js';

const SELL = {
  client: { to: '/vendor', icon: 'how_to_reg', label: 'Become a Partner' },
  vendor: { to: '/vendor', icon: 'inventory_2', label: 'List Your Solutions' },
  dealer: { to: '/vendor', icon: 'inventory_2', label: 'List Your Solutions' },
  freelancer: { to: '/pines', icon: 'engineering', label: 'Offer Your Services' },
  system_house: { to: '/pines', icon: 'engineering', label: 'Offer Your Services' },
  company: { to: '/pines', icon: 'engineering', label: 'Offer Your Services' },
};

export function menuFor(user, unread = 0) {
  if (!user) return [];
  const msgs = { to: '/messages', icon: 'forum', label: unread ? `Messages (${unread})` : 'Messages' };
  const meet = { to: '/meetings', icon: 'videocam', label: 'Meetings' };
  const support = { to: '/support', icon: 'support_agent', label: 'Support' };
  const settings = { to: '/profile', icon: 'manage_accounts', label: 'Profile & Settings' };
  const group = { to: '/businesses', icon: 'hub', label: 'The JTC Group' };
  if (isTeam(user)) {
    return [
      { head: 'Run the portal' },
      { to: '/admin', icon: 'admin_panel_settings', label: 'Operations Center' },
      { to: '/home', icon: 'apps', label: 'Portal Home' },
      { to: '/offerings-list', icon: 'grid_view', label: 'All Offerings' },
      { to: '/pricing', icon: 'sell', label: 'Price List (MRP)' },
      { to: '/marketplace', icon: 'storefront', label: 'Partner Solutions' },
      { to: '/pines', icon: 'engineering', label: 'Jaipur Technology Listings' },
      group,
      { head: 'Talk' }, msgs, meet, settings,
    ];
  }
  if (user.role === 'partner') {
    return [{ to: '/partner', icon: 'account_balance', label: 'Partner Portal' }, group, { head: 'Talk' }, msgs, meet, support, settings];
  }
  if (!['customer', 'provider'].includes(user.role)) return [settings];
  // Waiting for the team's approval (or turned down): no sections, offerings or prices yet (Rules R23.3)
  if (user.access?.memberStatus && user.access.memberStatus !== 'approved' && user.role === 'customer') {
    return [
      { to: '/dashboard', icon: 'space_dashboard', label: 'My Dashboard' },
      { to: '/business', icon: 'badge', label: 'My Profile Page' },
      { to: '/welcome?edit=1', icon: 'apartment', label: 'Company Profile' },
      { head: 'Talk' }, msgs, support, { to: '/contact', icon: 'mail', label: 'Contact Us' }, settings,
    ];
  }
  const seller = user.role === 'provider';
  const aud = user.access?.audience || 'client';
  const products = ['vendor', 'dealer'].includes(aud);
  const vendorConsole = { to: '/vendor', icon: 'inventory_2', label: 'Vendor Console' };
  const pinesConsole = { to: '/pines', icon: 'engineering', label: 'Pines Console' };
  return [
    ...(user.access?.advanced ? [{ to: '/advanced', icon: 'workspace_premium', label: 'Advanced (for you)' }] : []),
    { to: '/dashboard', icon: 'space_dashboard', label: seller ? 'Provider Dashboard' : 'My Dashboard' },
    { to: '/home', icon: 'apps', label: 'Grow, Run, Visibility, Finance' },
    { to: '/offerings-list', icon: 'grid_view', label: 'All Offerings' },
    { to: '/pricing', icon: 'sell', label: 'Price List' },
    { head: 'Work' },
    ...(seller ? [{ to: '/quotes', icon: 'request_quote', label: 'Quote Requests' }] : []),
    { to: '/deals', icon: 'handshake', label: 'Deals' },
    { to: '/problems', icon: 'report', label: 'Problems & Solutions' },
    ...(aud === 'freelancer' ? [] : [{ to: '/engineers', icon: 'engineering', label: 'Request an Engineer' }]),
    { to: '/my-requests', icon: seller ? 'shopping_bag' : 'assignment', label: seller ? 'My Purchases & Requests' : 'My Requests' },
    { to: '/tools', icon: 'construction', label: 'Free Business Tools' },
    { head: seller ? 'Partner work' : 'Partner solutions' },
    ...(seller ? (products ? [vendorConsole, pinesConsole] : [pinesConsole, vendorConsole]) : []),
    ...(seller ? [{ to: '/resell', icon: 'sell', label: 'Resell JTC Products' }] : []),
    { to: '/marketplace', icon: 'storefront', label: 'Partner Solutions' },
    ...(seller ? [] : [SELL[aud] || SELL.client]),
    { head: 'Your profile' },
    { to: '/business', icon: 'badge', label: 'My Profile Page' },
    group,
    { head: 'Talk' }, msgs, meet, support, settings,
  ];
}
