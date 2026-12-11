package app.customers;

public class CustomerAssembler {

    public CustomerDto toDto(CustomerData data) {
        return new CustomerDto(
            data.id(),
            data.name()
        );
    }

    public CustomerResponse toResponse(CustomerData data) {
        return new CustomerResponse(
            data.id(),
            data.name().strip()
        );
    }
}
