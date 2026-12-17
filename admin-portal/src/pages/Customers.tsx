import { useState } from 'react';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { Search, Plus, Phone, MapPin, CreditCard, ToggleLeft, ToggleRight, RefreshCw, CheckCircle2, XCircle, Clock, Receipt, UserPlus } from 'lucide-react';
import toast from 'react-hot-toast';
import api from '../services/api';

const defaultForm = { shopName: '', ownerName: '', phone: '', email: '', address: '', area: '', route: '', creditLimit: 0, taxNumber: '', notes: '' };

type Approval = '' | 'PENDING' | 'APPROVED' | 'REJECTED';

const approvalTabs: { key: Approval; label: string }[] = [
  { key: '', label: 'All' },
  { key: 'PENDING', label: 'Pending approval' },
  { key: 'APPROVED', label: 'Approved' },
  { key: 'REJECTED', label: 'Rejected' },
];

function ApprovalBadge({ status }: { status?: string }) {
  if (!status || status === 'APPROVED') return null;
  return status === 'PENDING' ? (
    <span className="inline-flex items-center gap-1 text-xs font-medium px-2 py-0.5 rounded-full bg-amber-100 text-amber-800">
      <Clock size={12} /> Pending approval
    </span>
  ) : (
    <span className="inline-flex items-center gap-1 text-xs font-medium px-2 py-0.5 rounded-full bg-red-100 text-red-700">
      <XCircle size={12} /> Rejected
    </span>
  );
}

const errorMessage = (e: any, fallback: string) => e?.response?.data?.message || fallback;

export default function Customers() {
  const qc = useQueryClient();
  const [search, setSearch] = useState('');
  const [area, setArea] = useState('');
  const [showModal, setShowModal] = useState(false);
  const [form, setForm] = useState(defaultForm);
  const [selected, setSelected] = useState<any>(null);
  const [approval, setApproval] = useState<Approval>('');
  const [rejecting, setRejecting] = useState<any>(null);
  const [rejectReason, setRejectReason] = useState('');

  const { data: customers = [], isLoading, refetch } = useQuery({
    queryKey: ['customers', search, area, approval],
    queryFn: () => api.get('/customers', {
      params: { search, area, includePending: true, ...(approval ? { approvalStatus: approval } : {}) },
    }).then(r => r.data),
    staleTime: 0,
    refetchOnWindowFocus: true,
    refetchInterval: 30000,
  });

  const { data: pendingList = [] } = useQuery({
    queryKey: ['customers', 'pending-count'],
    queryFn: () => api.get('/customers', { params: { approvalStatus: 'PENDING' } }).then(r => r.data),
    refetchInterval: 30000,
  });

  const review = useMutation({
    mutationFn: ({ id, action, reason }: { id: string; action: 'approve' | 'reject'; reason?: string }) =>
      api.post(`/customers/${id}/${action}`, reason ? { reason } : {}),
    onSuccess: (r, v) => {
      qc.invalidateQueries({ queryKey: ['customers'] });
      toast.success(v.action === 'approve' ? 'Customer approved' : 'Customer rejected');
      setRejecting(null); setRejectReason('');
      if (selected?.id === v.id) setSelected(r.data);
    },
    onError: (e) => toast.error(errorMessage(e, 'Failed to update customer')),
  });

  const { data: detail } = useQuery({
    queryKey: ['customer-detail', selected?.id],
    queryFn: () => api.get(`/customers/${selected?.id}`).then(r => r.data),
    enabled: !!selected,
  });

  const createCustomer = useMutation({
    mutationFn: (data: typeof form) => api.post('/customers', data),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ['customers'] }); toast.success('Customer added!'); setShowModal(false); setForm(defaultForm); },
    onError: (e) => toast.error(errorMessage(e, 'Failed to add customer')),
  });

  const toggleActive = useMutation({
    mutationFn: ({ id, isActive }: { id: string; isActive: boolean }) => api.put(`/customers/${id}`, { isActive }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ['customers'] }); toast.success('Customer updated'); },
    onError: () => toast.error('Failed to update customer'),
  });

  return (
    <div className="space-y-5">
      <div className="flex flex-col sm:flex-row gap-3 justify-between">
        <div className="flex gap-2 flex-1">
          <div className="relative flex-1">
            <Search size={15} className="absolute left-3 top-1/2 -translate-y-1/2 text-gray-400" />
            <input value={search} onChange={e => setSearch(e.target.value)} placeholder="Search customers..." className="input pl-9" />
          </div>
          <input value={area} onChange={e => setArea(e.target.value)} placeholder="Filter by area" className="input w-40" />
        </div>
        <div className="flex gap-2">
          <button onClick={() => refetch()} className="btn-secondary flex items-center gap-2 whitespace-nowrap">
            <RefreshCw size={14} /> Refresh
          </button>
          <button onClick={() => setShowModal(true)} className="btn-primary flex items-center gap-2 whitespace-nowrap">
            <Plus size={16} /> Add Customer
          </button>
        </div>
      </div>

      {pendingList.length > 0 && approval !== 'PENDING' && (
        <button
          onClick={() => setApproval('PENDING')}
          className="w-full flex items-center gap-3 rounded-xl border border-amber-200 bg-amber-50 px-4 py-3 text-left text-sm text-amber-900 hover:bg-amber-100"
        >
          <UserPlus size={18} className="text-amber-600 shrink-0" />
          <span className="flex-1">
            <b>{pendingList.length} new customer{pendingList.length === 1 ? '' : 's'}</b> added by salesmen {pendingList.length === 1 ? 'is' : 'are'} waiting for your approval.
            Orders cannot be taken for them until approved.
          </span>
          <span className="font-semibold whitespace-nowrap">Review →</span>
        </button>
      )}

      <div className="flex gap-1 overflow-x-auto border-b border-gray-200">
        {approvalTabs.map(t => (
          <button
            key={t.key}
            onClick={() => setApproval(t.key)}
            className={`px-4 py-2 text-sm font-medium whitespace-nowrap border-b-2 -mb-px transition-colors ${approval === t.key ? 'border-[#8D1B3D] text-[#8D1B3D]' : 'border-transparent text-gray-500 hover:text-gray-800'}`}
          >
            {t.label}
            {t.key === 'PENDING' && pendingList.length > 0 && (
              <span className="ml-1.5 rounded-full bg-amber-500 px-1.5 py-0.5 text-[10px] font-bold text-white">{pendingList.length}</span>
            )}
          </button>
        ))}
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
        {isLoading ? (
          <div className="col-span-3 text-center py-12 text-gray-400">Loading...</div>
        ) : customers.map((c: any) => (
          <div key={c.id} className="card p-5 hover:shadow-md transition-shadow cursor-pointer" onClick={() => setSelected(c)}>
            <div className="flex items-start justify-between mb-3">
              <div>
                <h3 className="font-semibold text-gray-900">{c.shopName}</h3>
                <p className="text-sm text-gray-500">{c.ownerName}</p>
                <div className="mt-1"><ApprovalBadge status={c.approvalStatus} /></div>
              </div>
              {c.approvalStatus === 'APPROVED' && <button
                onClick={e => { e.stopPropagation(); toggleActive.mutate({ id: c.id, isActive: !c.isActive }); }}
                className={`flex items-center gap-1 text-xs font-medium px-2 py-0.5 rounded-full transition-colors ${c.isActive ? 'bg-green-100 text-green-700 hover:bg-green-200' : 'bg-gray-100 text-gray-500 hover:bg-gray-200'}`}
                title={c.isActive ? 'Click to deactivate' : 'Click to activate'}
              >
                {c.isActive ? <ToggleRight size={13} /> : <ToggleLeft size={13} />}
                {c.isActive ? 'Active' : 'Inactive'}
              </button>}
            </div>
            <div className="space-y-1.5 text-sm text-gray-600">
              <div className="flex items-center gap-2"><Phone size={13} className="text-[#8D1B3D]" />{c.phone}</div>
              <div className="flex items-center gap-2"><MapPin size={13} className="text-[#8D1B3D]" />{c.area}{c.route ? ` — ${c.route}` : ''}</div>
              <div className="flex items-center gap-2"><CreditCard size={13} className="text-[#8D1B3D]" />Credit: SAR {c.creditLimit?.toFixed(0)}</div>
              {c.vatNumber && <div className="flex items-center gap-2"><Receipt size={13} className="text-[#8D1B3D]" />VAT {c.vatNumber}</div>}
            </div>
            {c.approvalStatus !== 'APPROVED' && (
              <div className="mt-3 pt-3 border-t border-gray-100 text-xs text-gray-500">
                Added by <b className="text-gray-700">{c.createdBy?.name || 'a salesman'}</b> · {new Date(c.createdAt).toLocaleDateString()}
                {c.rejectionReason && <p className="mt-1 text-red-600">Reason: {c.rejectionReason}</p>}
                {c.approvalStatus === 'PENDING' && (
                  <div className="mt-2 flex gap-2">
                    <button
                      onClick={e => { e.stopPropagation(); review.mutate({ id: c.id, action: 'approve' }); }}
                      disabled={review.isPending}
                      className="flex-1 inline-flex items-center justify-center gap-1 rounded-lg bg-green-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-green-700 disabled:opacity-50"
                    >
                      <CheckCircle2 size={14} /> Approve
                    </button>
                    <button
                      onClick={e => { e.stopPropagation(); setRejecting(c); }}
                      className="flex-1 inline-flex items-center justify-center gap-1 rounded-lg border border-red-200 px-3 py-1.5 text-xs font-semibold text-red-700 hover:bg-red-50"
                    >
                      <XCircle size={14} /> Reject
                    </button>
                  </div>
                )}
              </div>
            )}
          </div>
        ))}
        {!isLoading && customers.length === 0 && (
          <div className="col-span-3 text-center py-12 text-gray-400">No customers found</div>
        )}
      </div>

      {/* Reject Customer Modal */}
      {rejecting && (
        <div className="fixed inset-0 bg-black/40 flex items-center justify-center z-50 p-4">
          <div className="bg-white rounded-2xl w-full max-w-md p-6 space-y-4">
            <h3 className="font-bold text-lg">Reject {rejecting.shopName}?</h3>
            <p className="text-sm text-gray-500">The salesman sees this reason and can correct the details and resubmit.</p>
            <textarea
              value={rejectReason}
              onChange={e => setRejectReason(e.target.value)}
              placeholder="e.g. VAT number does not match the certificate"
              className="input min-h-[90px]"
              autoFocus
            />
            <div className="flex gap-3">
              <button onClick={() => { setRejecting(null); setRejectReason(''); }} className="btn-secondary flex-1">Cancel</button>
              <button
                onClick={() => review.mutate({ id: rejecting.id, action: 'reject', reason: rejectReason.trim() })}
                disabled={!rejectReason.trim() || review.isPending}
                className="flex-1 rounded-lg bg-red-600 px-4 py-2 font-semibold text-white hover:bg-red-700 disabled:opacity-50"
              >
                Reject customer
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Add Customer Modal */}
      {showModal && (
        <div className="fixed inset-0 bg-black/40 flex items-center justify-center z-50 p-4">
          <div className="bg-white rounded-2xl w-full max-w-lg max-h-[90vh] overflow-y-auto">
            <div className="bg-[#8D1B3D] px-6 py-4 rounded-t-2xl flex items-center justify-between sticky top-0">
              <h3 className="text-white font-bold text-lg">Add New Customer</h3>
              <button onClick={() => setShowModal(false)} className="text-white/70 hover:text-white text-2xl leading-none">×</button>
            </div>
            <div className="p-6 space-y-4">
              {[
                { label: 'Shop Name *', key: 'shopName', type: 'text' },
                { label: 'Owner Name *', key: 'ownerName', type: 'text' },
                { label: 'Phone *', key: 'phone', type: 'tel' },
                { label: 'Email', key: 'email', type: 'email' },
                { label: 'Address *', key: 'address', type: 'text' },
                { label: 'Area *', key: 'area', type: 'text' },
                { label: 'Route', key: 'route', type: 'text' },
                { label: 'Credit Limit (SAR)', key: 'creditLimit', type: 'number' },
                // Saudi identifiers — a valid VAT number makes this a standard
                // (rather than simplified) tax invoice customer under ZATCA rules
                { label: 'VAT Number (15 digits, 3…3)', key: 'vatNumber', type: 'text' },
                { label: 'Commercial Registration (10 digits)', key: 'crNumber', type: 'text' },
                // Saudi National Address
                { label: 'Building Number (4 digits)', key: 'buildingNumber', type: 'text' },
                { label: 'Street', key: 'street', type: 'text' },
                { label: 'District', key: 'district', type: 'text' },
                { label: 'City', key: 'city', type: 'text' },
                { label: 'Postal Code (5 digits)', key: 'postalCode', type: 'text' },
                { label: 'Additional Number (4 digits)', key: 'additionalNumber', type: 'text' },
              ].map(({ label, key, type }) => (
                <div key={key}>
                  <label className="block text-sm font-medium text-gray-700 mb-1">{label}</label>
                  <input
                    type={type}
                    value={(form as any)[key]}
                    onChange={e => setForm({ ...form, [key]: type === 'number' ? Number(e.target.value) : e.target.value })}
                    className="input"
                  />
                </div>
              ))}
              <div className="flex gap-3 pt-2">
                <button onClick={() => setShowModal(false)} className="btn-secondary flex-1">Cancel</button>
                <button onClick={() => createCustomer.mutate(form)} disabled={createCustomer.isPending} className="btn-primary flex-1">
                  {createCustomer.isPending ? 'Saving...' : 'Add Customer'}
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Customer Detail Modal */}
      {selected && (
        <div className="fixed inset-0 bg-black/40 flex items-center justify-center z-50 p-4">
          <div className="bg-white rounded-2xl w-full max-w-2xl max-h-[90vh] overflow-y-auto">
            <div className="bg-[#8D1B3D] px-6 py-4 rounded-t-2xl flex items-center justify-between sticky top-0">
              <h3 className="text-white font-bold text-lg">{selected.shopName}</h3>
              <button onClick={() => setSelected(null)} className="text-white/70 hover:text-white text-2xl leading-none">×</button>
            </div>
            <div className="p-6 space-y-5">
              <div className="grid grid-cols-2 gap-4 text-sm">
                <div><p className="text-gray-400">Owner</p><p className="font-semibold">{selected.ownerName}</p></div>
                <div><p className="text-gray-400">Phone</p><p className="font-semibold">{selected.phone}</p></div>
                <div><p className="text-gray-400">Area</p><p className="font-semibold">{selected.area}</p></div>
                <div><p className="text-gray-400">Route</p><p className="font-semibold">{selected.route || '-'}</p></div>
                <div><p className="text-gray-400">Credit Limit</p><p className="font-semibold">SAR {selected.creditLimit}</p></div>
                <div><p className="text-gray-400">VAT Number</p><p className="font-semibold">{selected.vatNumber || '-'}</p></div>
                <div><p className="text-gray-400">CR Number</p><p className="font-semibold">{selected.crNumber || '-'}</p></div>
                <div><p className="text-gray-400">Invoice type</p><p className="font-semibold">{selected.vatNumber ? 'Standard tax invoice' : 'Simplified tax invoice'}</p></div>
                <div><p className="text-gray-400">Added by</p><p className="font-semibold">{selected.createdBy?.name || '-'}</p></div>
                <div>
                  <p className="text-gray-400">Approval</p>
                  <p className="font-semibold">
                    {selected.approvalStatus === 'APPROVED' ? `Approved${selected.approvedBy ? ` by ${selected.approvedBy.name}` : ''}` : <ApprovalBadge status={selected.approvalStatus} />}
                  </p>
                </div>
              </div>

              {selected.approvalStatus === 'PENDING' && (
                <div className="flex gap-3">
                  <button
                    onClick={() => review.mutate({ id: selected.id, action: 'approve' })}
                    disabled={review.isPending}
                    className="flex-1 inline-flex items-center justify-center gap-2 rounded-lg bg-green-600 px-4 py-2 font-semibold text-white hover:bg-green-700 disabled:opacity-50"
                  >
                    <CheckCircle2 size={16} /> Approve customer
                  </button>
                  <button
                    onClick={() => setRejecting(selected)}
                    className="flex-1 inline-flex items-center justify-center gap-2 rounded-lg border border-red-200 px-4 py-2 font-semibold text-red-700 hover:bg-red-50"
                  >
                    <XCircle size={16} /> Reject
                  </button>
                </div>
              )}

              {detail?.orders?.length > 0 && (
                <div>
                  <h4 className="font-semibold mb-2">Recent Orders</h4>
                  <div className="space-y-2">
                    {detail.orders.slice(0, 5).map((o: any) => (
                      <div key={o.id} className="flex items-center justify-between bg-gray-50 rounded-lg p-3 text-sm">
                        <span className="font-mono text-[#8D1B3D]">{o.orderNumber}</span>
                        <span className="text-gray-500">{new Date(o.createdAt).toLocaleDateString()}</span>
                        <span className="font-semibold">SAR {o.total?.toFixed(2)}</span>
                        <span className={`badge-${o.status.toLowerCase()}`}>{o.status}</span>
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
