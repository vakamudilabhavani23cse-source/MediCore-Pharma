
import getBatches from '@salesforce/apex/MediCoreBatchExpiryController.getBatches';
import { LightningElement, api, wire } from 'lwc';

export default class MediCoreBatchExpiryTimeline extends LightningElement {
    @api recordId;

    batches = [];
    error;
    isLoading = true;

    @wire(getBatches, { medicineId: '$recordId' })
    wiredBatches({ error, data }) {
        this.isLoading = false;

        if (data) {
            this.error = undefined;

            this.batches = data.map(batch => {
                let risk = 'Safe';
                let statusClass = 'safe';
                let cardClass = 'batch-card safe-card';

                if (batch.daysUntilExpiry < 0) {
                    risk = 'Expired';
                    statusClass = 'expired';
                    cardClass = 'batch-card expired-card';
                } else if (batch.daysUntilExpiry <= 30) {
                    risk = 'Near Expiry';
                    statusClass = 'near-expiry';
                    cardClass = 'batch-card near-expiry-card';
                }

                return {
                    ...batch,
                    risk,
                    statusClass,
                    cardClass,
                    expiryDate: batch.expiryDate || 'Not Available',
                    warehouse: batch.warehouse || 'Not Assigned',
                    availableQuantity: batch.availableQuantity ?? 0,
                    reservedQuantity: batch.reservedQuantity ?? 0,
                    daysUntilExpiry: batch.daysUntilExpiry ?? 'Unknown'
                };
            });
        } else if (error) {
            this.batches = [];
            this.error = error;
            console.error('Error loading batches:', error);
        }
    }

    get hasBatches() {
        return this.batches.length > 0;
    }

    get hasError() {
        return !!this.error;
    }
}
