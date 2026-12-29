// Royal Reward Card shared browser configuration.
// Supabase publishable/anon key is intended for browser use with strict RLS.
// Never place a service_role or secret key in this file.
window.SUPABASE_URL = 'https://yqshgkfdawobmjsilqpf.supabase.co';
window.SUPABASE_ANON_KEY = 'sb_publishable_ApgT8tGC05E2VLg3a3_-gQ_LZWuFwyg';

// Backward-compatible master list: legacy categories remain available so
// existing shops keep their saved category labels; new categories are additive.
window.BUSINESS_CATEGORIES = {
  "Food & Dining": [
    "Hotel",
    "Restaurant",
    "Family Dining",
    "Fast Food / Quick Bite",
    "Biryani Point",
    "Cloud Kitchen",
    "Tiffin Center",
    "Bakery",
    "Sweets & Snacks Shop",
    "Meat / Seafood Shop",
    "Pickle / Homemade Food Store",
    "Tea Point / Chai Shop",
    "Coffee Shop / Cafe",
    "Juice & Shake Bar",
    "Bakery & Cake Shop",
    "Fast Food / Street Food",
    "Tiffin Center / Breakfast",
    "Restaurant / Dine-In",
    "Sweet Shop / Mithai",
    "Ice Cream & Desserts",
    "Pickle & Homemade Foods",
    "Dairy & Milk Products",
    "Catering Services"
  ],
  "Drinks & Cafes": [
    "Tea Point",
    "Coffee Shop / Cafe",
    "Juice Center",
    "Milkshake / Lassi Point",
    "Ice Cream Parlour"
  ],
  "Grocery & Daily Needs": [
    "Kirana Store",
    "Super Market",
    "Provision Store",
    "Organic / Dry Fruits Store",
    "Dairy / Milk Parlour",
    "Fruits & Vegetables Shop"
  ],
  "Beauty & Wellness": [
    "Saloon (Men's)",
    "Beauty Parlour (Women's)",
    "Unisex Salon & Spa",
    "Nail / Makeup Studio",
    "Gym & Fitness Center"
  ],
  "Retail & Other Services": [
    "Medical / Pharmacy",
    "Mobile & Accessories Shop",
    "Clothing / Boutique",
    "Footwear Store",
    "Car / Bike Wash & Detailing",
    "Pet Shop / Grooming",
    "Opticals",
    "Laundry / Dry Cleaning",
    "Stationery & Gift Shop",
    "Custom / Other"
  ],
  "Retail & Daily Needs": [
    "Kirana / General Store",
    "Supermarket / Mini Mart",
    "Fruits & Vegetables",
    "Medical / Pharmacy",
    "Clothing & Apparel",
    "Footwear Store",
    "Mobile & Accessories",
    "Electronics & Appliances",
    "Hardware & Electricals",
    "Stationery & Gift Shop",
    "Optical & Eyewear",
    "Jewellery & Watch Store",
    "Pooja & Festival Store"
  ],
  "Beauty, Salon & Wellness": [
    "Men's Salon / Barbershop",
    "Women's Beauty Parlour",
    "Unisex Salon & Spa",
    "Gym & Fitness Center",
    "Yoga & Wellness Studio",
    "Skin & Dental Clinic",
    "Ayurvedic & Herbal Store",
    "Diagnostic Center"
  ],
  "Automotive & Services": [
    "Car Wash & Detailing",
    "Bike Service & Repair",
    "Car Service & Garage",
    "Tyre & Battery Shop",
    "Fuel / EV Charging Station",
    "Driving School"
  ],
  "Home, Tech & Local Services": [
    "Laundry & Dry Cleaning",
    "Tailoring & Boutique",
    "Xerox / Printing & Studio",
    "AC / Appliance Repair",
    "Plumber & Electrician",
    "Water Bottle / Can Delivery",
    "Courier & Logistics",
    "Computer & Laptop Repair"
  ],
  "Pets & Lifestyle": [
    "Pet Shop & Accessories",
    "Pet Grooming & Vet",
    "Flower Shop / Nursery",
    "Bookstore / Library",
    "Sports & Gaming Zone",
    "Event Planners & Decorators"
  ],
  "Other / Custom": []
};

window.RRC = window.RRC || {};
window.RRC.IST = 'Asia/Kolkata';
window.RRC.formatIST = function(value, withTime = true) {
  if (!value) return '—';
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  return new Intl.DateTimeFormat('en-IN', {
    timeZone: window.RRC.IST,
    day: '2-digit', month: 'short', year: 'numeric',
    ...(withTime ? {hour:'2-digit', minute:'2-digit', hour12:true} : {})
  }).format(date);
};
window.RRC.currency = function(value) {
  return new Intl.NumberFormat('en-IN',{style:'currency',currency:'INR',maximumFractionDigits:0}).format(Number(value)||0);
};
window.RRC.query = function(name) {
  return new URLSearchParams(window.location.search).get(name);
};
window.RRC.escapeHTML = function(value) {
  return String(value ?? '').replace(/[&<>"']/g, ch => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]));
};
window.RRC.toast = function(message, type='success') {
  let node=document.getElementById('rrc-global-toast');
  if(!node){node=document.createElement('div');node.id='rrc-global-toast';node.setAttribute('role','status');node.style.cssText='position:fixed;z-index:99999;left:16px;right:16px;bottom:18px;max-width:520px;margin:auto;padding:14px 16px;border-radius:14px;background:#141414;color:#fff;border:1px solid #D4AF37;box-shadow:0 12px 35px #0008;font:700 14px system-ui;display:none';document.body.appendChild(node);}
  node.textContent=message;
  node.style.borderColor=type==='error'?'#DC2626':type==='warning'?'#D4AF37':'#22C55E';
  node.style.display='block';
  clearTimeout(window.RRC._toastTimer);
  window.RRC._toastTimer=setTimeout(()=>node.style.display='none',3200);
};
window.RRC.exportCSV = function(filename, rows) {
  if(!Array.isArray(rows)||!rows.length){window.RRC.toast('No data available to export.','warning');return;}
  const cols=Object.keys(rows[0]);
  const cell=v=>'"'+String(v??'').replace(/"/g,'""')+'"';
  const csv=[cols.map(cell).join(','),...rows.map(row=>cols.map(k=>cell(row[k])).join(','))].join('\r\n');
  const blob=new Blob(['\\ufeff',csv],{type:'text/csv;charset=utf-8;'});
  const url=URL.createObjectURL(blob),a=document.createElement('a');
  a.href=url;a.download=filename;a.click();URL.revokeObjectURL(url);
};
